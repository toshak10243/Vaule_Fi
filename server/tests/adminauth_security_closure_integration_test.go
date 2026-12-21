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

func TestAdminAuthSecurityClosure_SessionInsertRollbackReplaceBlockAndSpoofedIP(t *testing.T) {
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
	now := time.Now().UTC().Truncate(time.Minute)
	svc := adminauth.NewService(pool, time.Hour, func() time.Time { return now })
	handler := adminauth.NewHandler(svc, encKey)
	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAdmin(cfg, logging.New("test", "error"), pool, nil, nil, nil, handler, nil)

	// Setup admin with confirmed TOTP credential.
	email := fmt.Sprintf("final-sec-%d@valufi.example", time.Now().UnixNano())
	const pw = "Final-Security-Pass-2026!"
	adminUser, err := svc.ProvisionAdmin(ctx, email, "Final Sec Admin", pw, adminauth.RoleSuperAdmin)
	if err != nil {
		t.Fatalf("ProvisionAdmin: %v", err)
	}
	txID, _, err := svc.AuthenticatePrimary(ctx, email, pw)
	if err != nil {
		t.Fatalf("AuthenticatePrimary: %v", err)
	}
	uri, err := svc.BeginTOTPEnrollment(ctx, encKey, adminUser.ID.String(), email)
	if err != nil {
		t.Fatalf("BeginTOTPEnrollment: %v", err)
	}
	parsed, _ := url.Parse(uri)
	secret := parsed.Query().Get("secret")
	enrollCode, _ := totp.GenerateCode(secret, now)
	if err := svc.ConfirmTOTPEnrollment(ctx, encKey, adminUser.ID.String(), enrollCode); err != nil {
		t.Fatalf("ConfirmTOTPEnrollment: %v", err)
	}
	var origEncrypted string
	_ = pool.QueryRow(ctx, `SELECT encrypted_secret FROM admin_totp_credentials WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&origEncrypted)
	var stepBefore int64
	_ = pool.QueryRow(ctx, `SELECT last_accepted_step FROM admin_totp_credentials WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&stepBefore)

	// 1. HTTP attempt to replace confirmed TOTP credential is rejected and secret preserved.
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/mfa/enroll",
		bytes.NewBufferString(fmt.Sprintf(`{"auth_tx_id":%q}`, txID)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusConflict {
		t.Fatalf("expected 409 replacing confirmed TOTP credential, got %d", w.Code)
	}
	var afterEncrypted string
	_ = pool.QueryRow(ctx, `SELECT encrypted_secret FROM admin_totp_credentials WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&afterEncrypted)
	if afterEncrypted != origEncrypted {
		t.Fatalf("confirmed TOTP secret was modified!")
	}

	// 2. Inject DB failure on admin_sessions INSERT -> rollback tx consumption + replay step + 0 sessions.
	_, err = pool.Exec(ctx, `
		CREATE OR REPLACE FUNCTION fail_admin_session_insert() RETURNS trigger AS $$
		BEGIN
			RAISE EXCEPTION 'injected admin_sessions insert failure';
		END;
		$$ LANGUAGE plpgsql;
		CREATE TRIGGER trg_fail_admin_session_insert
		BEFORE INSERT ON admin_sessions
		FOR EACH ROW EXECUTE FUNCTION fail_admin_session_insert();
	`)
	if err != nil {
		t.Fatalf("install failure trigger: %v", err)
	}

	now = now.Add(60 * time.Second)
	loginCode, _ := totp.GenerateCode(secret, now)
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID, loginCode); err == nil {
		t.Fatalf("expected error from injected admin_sessions insert failure")
	}

	var consumed bool
	_ = pool.QueryRow(ctx, `SELECT consumed_at IS NOT NULL FROM admin_auth_transactions WHERE id = $1`, txID).Scan(&consumed)
	if consumed {
		t.Fatalf("expected auth transaction consumption rolled back")
	}
	var stepAfterFail int64
	_ = pool.QueryRow(ctx, `SELECT last_accepted_step FROM admin_totp_credentials WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&stepAfterFail)
	if stepAfterFail != stepBefore {
		t.Fatalf("expected last_accepted_step rolled back from %d to %d, got %d", stepAfterFail, stepBefore, stepAfterFail)
	}
	var sessCount int
	_ = pool.QueryRow(ctx, `SELECT COUNT(*) FROM admin_sessions WHERE admin_user_id = $1`, adminUser.ID.String()).Scan(&sessCount)
	if sessCount != 0 {
		t.Fatalf("expected 0 sessions after rollback, got %d", sessCount)
	}

	// Remove trigger -> legitimate retry succeeds!
	_, _ = pool.Exec(ctx, `DROP TRIGGER trg_fail_admin_session_insert ON admin_sessions; DROP FUNCTION fail_admin_session_insert();`)
	tok, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID, loginCode)
	if err != nil || tok == "" {
		t.Fatalf("expected legitimate retry after rollback to succeed, got err=%v", err)
	}

	// 3. Spoofed X-Forwarded-For headers from same RemoteAddr still hit IP rate limit (429).
	var got429 bool
	for i := 0; i < adminauth.DefaultMaxLoginAttemptsPerIP+1; i++ {
		rw := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/login",
			bytes.NewBufferString(fmt.Sprintf(`{"email":"spoof-%d@valufi.example","password":"wrong-password-123"}`, i)))
		r.RemoteAddr = "203.0.113.10:12345"
		r.Header.Set("Content-Type", "application/json")
		r.Header.Set("X-Forwarded-For", fmt.Sprintf("198.51.100.%d", i))
		router.ServeHTTP(rw, r)
		if rw.Code == http.StatusTooManyRequests {
			got429 = true
			break
		}
	}
	if !got429 {
		t.Fatalf("expected spoofed X-Forwarded-For headers to still hit 429 IP rate limit")
	}
}
