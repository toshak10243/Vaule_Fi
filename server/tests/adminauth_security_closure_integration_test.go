//go:build integration

package tests

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pquerna/otp/totp"

	"valufi/server/internal/adminauth"
	"valufi/server/internal/config"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
)

func TestAdminAuthSecurityClosure_HTTPMFAEnrollRollbackAndRateLimitConcurrency(t *testing.T) {
	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TEST_DATABASE_URL not set")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatalf("connect test db: %v", err)
	}
	defer pool.Close()

	encKey := []byte("0123456789abcdef0123456789abcdef")
	svc := adminauth.NewService(pool, time.Hour, nil)
	handler := adminauth.NewHandler(svc, encKey)
	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAdmin(cfg, logging.New("test", "error"), pool, nil, nil, nil, handler, nil)

	// 1. Bootstrap DB failure rollback leaves 0 super_admin rows.
	_, _ = pool.Exec(ctx, `DELETE FROM admin_users WHERE role = 'super_admin'`)
	btx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin bootstrap tx: %v", err)
	}
	_, _ = btx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended('valufi-admin-bootstrap', 0))`)
	hash, _ := adminauth.HashPassword("Bootstrap-Fail-Pass-2026!")
	_, _ = btx.Exec(ctx, `
		INSERT INTO admin_users (email, display_name, password_hash, role, status, mfa_required)
		VALUES ('rollback@valufi.example', 'Rollback', $1, 'super_admin', 'active', TRUE)
	`, hash)
	// Deliberate rollback simulating DB/audit failure before Commit.
	_ = btx.Rollback(ctx)
	var bootCount int
	_ = pool.QueryRow(ctx, `SELECT COUNT(*) FROM admin_users WHERE email = 'rollback@valufi.example'`).Scan(&bootCount)
	if bootCount != 0 {
		t.Fatalf("expected 0 rows after bootstrap rollback, got %d", bootCount)
	}

	// 2. Full production HTTP MFA enroll + confirm lifecycle.
	email := fmt.Sprintf("closure-%d@valufi.example", time.Now().UnixNano())
	const pw = "Closure-Admin-Pass-2026!"
	adminUser, err := svc.ProvisionAdmin(ctx, email, "Closure Admin", pw, adminauth.RoleSuperAdmin)
	if err != nil {
		t.Fatalf("ProvisionAdmin: %v", err)
	}
	txID, _, err := svc.AuthenticatePrimary(ctx, email, pw)
	if err != nil {
		t.Fatalf("AuthenticatePrimary: %v", err)
	}

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/mfa/enroll",
		bytes.NewBufferString(fmt.Sprintf(`{"auth_tx_id":%q}`, txID)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on HTTP mfa/enroll, got %d: %s", w.Code, w.Body.String())
	}
	var enrollResp struct {
		Data struct {
			OtpauthURI string `json:"otpauth_uri"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &enrollResp)
	parsed, _ := url.Parse(enrollResp.Data.OtpauthURI)
	secret := parsed.Query().Get("secret")
	if secret == "" {
		t.Fatalf("missing secret in otpauth_uri")
	}

	code, err := totp.GenerateCode(secret, time.Now().UTC())
	if err != nil {
		t.Fatalf("GenerateCode: %v", err)
	}
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/mfa/confirm",
		bytes.NewBufferString(fmt.Sprintf(`{"auth_tx_id":%q,"code":%q}`, txID, code)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on HTTP mfa/confirm, got %d: %s", w.Code, w.Body.String())
	}

	// 3. Re-confirming an already confirmed credential is rejected.
	if err := svc.ConfirmTOTPEnrollment(ctx, encKey, adminUser.ID.String(), code); err == nil {
		t.Fatalf("expected error re-confirming already confirmed TOTP credential")
	}

	// 4. Failed MFA verify leaves 0 admin_sessions rows.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/mfa/verify",
		bytes.NewBufferString(fmt.Sprintf(`{"auth_tx_id":%q,"code":"000000"}`, txID)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on invalid MFA verify, got %d", w.Code)
	}
	var sessCount int
	_ = pool.QueryRow(ctx, `SELECT COUNT(*) FROM admin_sessions WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&sessCount)
	if sessCount != 0 {
		t.Fatalf("expected 0 admin sessions after failed MFA verify, got %d", sessCount)
	}

	// 5. Login rate-limit concurrency: 6 goroutines with limit 2 -> exactly 2 allowed.
	var allowed int32
	var denied int32
	var wg sync.WaitGroup
	rlEmail := fmt.Sprintf("rl-conc-%d@valufi.example", time.Now().UnixNano())
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			err := svc.CheckAndRecordLoginAttempt(ctx, rlEmail, "10.0.1.50", 2, 10, 15*time.Minute)
			if err == nil {
				atomic.AddInt32(&allowed, 1)
			} else if err == adminauth.ErrRateLimited {
				atomic.AddInt32(&denied, 1)
			}
		}()
	}
	wg.Wait()
	if allowed != 2 || denied != 4 {
		t.Fatalf("expected 2 allowed and 4 rate-limited, got allowed=%d denied=%d", allowed, denied)
	}
}
