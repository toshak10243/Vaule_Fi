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
	"valufi/server/internal/sessions"
)

func TestAdminAuthIntegration_RateLimitIsolationLogoutAndRBAC(t *testing.T) {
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

	now := time.Date(2026, 12, 21, 11, 0, 0, 0, time.UTC)
	svc := adminauth.NewService(pool, time.Hour, func() time.Time { return now })
	encKey := []byte("0123456789abcdef0123456789abcdef")
	handler := adminauth.NewHandler(svc, encKey)
	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAdmin(cfg, logging.New("test", "error"), pool, nil, nil, nil, handler, nil)

	// 1. Account rate limit (max 2) + isolation between accounts.
	if err := svc.CheckAndRecordLoginAttempt(ctx, "a@valufi.example", "10.0.0.1", 2, 10, 15*time.Minute); err != nil {
		t.Fatalf("attempt 1 failed: %v", err)
	}
	if err := svc.CheckAndRecordLoginAttempt(ctx, "a@valufi.example", "10.0.0.1", 2, 10, 15*time.Minute); err != nil {
		t.Fatalf("attempt 2 failed: %v", err)
	}
	if err := svc.CheckAndRecordLoginAttempt(ctx, "a@valufi.example", "10.0.0.1", 2, 10, 15*time.Minute); err != adminauth.ErrRateLimited {
		t.Fatalf("expected ErrRateLimited on account A attempt 3, got %v", err)
	}
	// Account B on same IP is NOT blocked by account A's limit.
	if err := svc.CheckAndRecordLoginAttempt(ctx, "b@valufi.example", "10.0.0.1", 2, 10, 15*time.Minute); err != nil {
		t.Fatalf("expected account B to succeed, got %v", err)
	}

	// 2. IP rate limit across distinct accounts.
	if err := svc.CheckAndRecordLoginAttempt(ctx, "c@valufi.example", "10.0.0.9", 10, 1, 15*time.Minute); err != nil {
		t.Fatalf("ip attempt 1 failed: %v", err)
	}
	if err := svc.CheckAndRecordLoginAttempt(ctx, "d@valufi.example", "10.0.0.9", 10, 1, 15*time.Minute); err != adminauth.ErrRateLimited {
		t.Fatalf("expected ErrRateLimited on IP limit, got %v", err)
	}

	// 3. Window expiration allows fresh attempts.
	now = now.Add(16 * time.Minute)
	if err := svc.CheckAndRecordLoginAttempt(ctx, "a@valufi.example", "10.0.0.1", 2, 10, 15*time.Minute); err != nil {
		t.Fatalf("expected account A to succeed after window expiry, got %v", err)
	}

	// 4. Consumer JWT token is rejected on /api/v1/admin/me.
	tm, _ := sessions.NewTokenManager([]byte("fedcba9876543210fedcba9876543210"), sessions.DefaultIssuer, sessions.DefaultAudience, 15*time.Minute, nil)
	consumerTok, _, _ := tm.IssueAccessToken("user-1", "sess-1", "dev-1")
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/admin/me", nil)
	req.Header.Set("Authorization", "Bearer "+consumerTok)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for consumer token on admin route, got %d", w.Code)
	}

	// 5. Provision support_admin, complete MFA login, verify RBAC blocks POST /admin/users, then logout.
	email := fmt.Sprintf("sup-%d@valufi.example", time.Now().UnixNano())
	const pw = "Support-Admin-Pass-2026!"
	u, err := svc.ProvisionAdmin(ctx, email, "Support Admin", pw, adminauth.RoleSupportAdmin)
	if err != nil {
		t.Fatalf("ProvisionAdmin support: %v", err)
	}
	txID, _, err := svc.AuthenticatePrimary(ctx, email, pw)
	if err != nil {
		t.Fatalf("AuthenticatePrimary: %v", err)
	}
	uri, err := svc.BeginTOTPEnrollment(ctx, encKey, u.ID.String(), email)
	if err != nil {
		t.Fatalf("BeginTOTPEnrollment: %v", err)
	}
	parsed, _ := url.Parse(uri)
	secret := parsed.Query().Get("secret")
	c1, _ := totp.GenerateCode(secret, now)
	if err := svc.ConfirmTOTPEnrollment(ctx, encKey, u.ID.String(), c1); err != nil {
		t.Fatalf("ConfirmTOTPEnrollment: %v", err)
	}
	now = now.Add(60 * time.Second)
	c2, _ := totp.GenerateCode(secret, now)
	sessTok, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID, c2)
	if err != nil {
		t.Fatalf("CompleteMFAAndIssueSession: %v", err)
	}

	// support_admin cannot provision new admins (403).
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/users",
		bytes.NewBufferString(`{"email":"x@valufi.example","display_name":"X","password":"Long-Password-2026!","role":"audit_viewer"}`))
	req.Header.Set("Authorization", "Bearer "+sessTok)
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for support_admin on POST /admin/users, got %d", w.Code)
	}

	// Logout revokes session -> subsequent /admin/me returns 401.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/logout", nil)
	req.Header.Set("Authorization", "Bearer "+sessTok)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on logout, got %d", w.Code)
	}
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/api/v1/admin/me", nil)
	req.Header.Set("Authorization", "Bearer "+sessTok)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 after logout, got %d", w.Code)
	}

	// 6. Concurrent bootstrap advisory lock: clear prior test super_admins, then 6 goroutines -> exactly 1 created.
	if _, err := pool.Exec(ctx, `DELETE FROM admin_users WHERE role = 'super_admin'`); err != nil {
		t.Fatalf("clear prior test super_admins: %v", err)
	}
	var wins int32
	var wg sync.WaitGroup
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			tx, err := pool.Begin(ctx)
			if err != nil {
				return
			}
			defer func() { _ = tx.Rollback(ctx) }()
			if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended('valufi-admin-bootstrap', 0))`); err != nil {
				return
			}
			var cnt int
			if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM admin_users WHERE role = 'super_admin'`).Scan(&cnt); err != nil || cnt > 0 {
				return
			}
			hash, err := adminauth.HashPassword("Bootstrap-Super-Admin-2026!")
			if err != nil {
				return
			}
			if _, err := tx.Exec(ctx, `
				INSERT INTO admin_users (email, display_name, password_hash, role, status, mfa_required)
				VALUES ($1, 'Boot Admin', $2, 'super_admin', 'active', TRUE)
			`, fmt.Sprintf("boot-%d@valufi.example", idx), hash); err != nil {
				return
			}
			if err := tx.Commit(ctx); err == nil {
				atomic.AddInt32(&wins, 1)
			}
		}(i)
	}
	wg.Wait()
	if wins != 1 {
		t.Fatalf("expected exactly 1 concurrent bootstrap win, got %d", wins)
	}

	// Ensure unused json import isn't flagged.
	var _ = json.Marshal
}
