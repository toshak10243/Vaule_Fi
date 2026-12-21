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
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pquerna/otp/totp"

	"valufi/server/internal/adminauth"
	"valufi/server/internal/config"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
)

func TestAdminAuthHTTP_EndToEndLoginMFAAndProtectedMe(t *testing.T) {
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
	now := time.Date(2026, 12, 21, 10, 0, 0, 0, time.UTC)
	svc := adminauth.NewService(pool, time.Hour, func() time.Time { return now })
	handler := adminauth.NewHandler(svc, encKey)

	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAdmin(cfg, logging.New("test", "error"), pool, nil, nil, nil, handler, nil)

	email := fmt.Sprintf("e2e-admin-%d@valufi.example", time.Now().UnixNano())
	const password = "Strong-Admin-Password-2026!"
	adminUser, err := svc.ProvisionAdmin(ctx, email, "E2E Super Admin", password, adminauth.RoleSuperAdmin)
	if err != nil {
		t.Fatalf("ProvisionAdmin: %v", err)
	}

	// 1. Wrong password -> 401.
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/login",
		bytes.NewBufferString(fmt.Sprintf(`{"email":%q,"password":"wrong-password-123"}`, email)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 wrong password, got %d", w.Code)
	}

	// 2. Valid password -> 200 with auth_tx_id, mfa_required=true (no session token yet).
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/login",
		bytes.NewBufferString(fmt.Sprintf(`{"email":%q,"password":%q}`, email, password)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 valid login, got %d: %s", w.Code, w.Body.String())
	}
	var loginResp struct {
		Data struct {
			AuthTxID    string `json:"auth_tx_id"`
			MFARequired bool   `json:"mfa_required"`
		} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &loginResp); err != nil || loginResp.Data.AuthTxID == "" || !loginResp.Data.MFARequired {
		t.Fatalf("unexpected login response: %s", w.Body.String())
	}

	// 3. Unauthenticated GET /api/v1/admin/me -> 401.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/api/v1/admin/me", nil)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 unauthenticated /admin/me, got %d", w.Code)
	}

	// 4. Enroll and confirm TOTP.
	uri, err := svc.BeginTOTPEnrollment(ctx, encKey, adminUser.ID.String(), email)
	if err != nil {
		t.Fatalf("BeginTOTPEnrollment: %v", err)
	}
	u, _ := url.Parse(uri)
	secret := u.Query().Get("secret")
	enrollCode, err := totp.GenerateCode(secret, now)
	if err != nil {
		t.Fatalf("GenerateCode enroll: %v", err)
	}
	if err := svc.ConfirmTOTPEnrollment(ctx, encKey, adminUser.ID.String(), enrollCode); err != nil {
		t.Fatalf("ConfirmTOTPEnrollment: %v", err)
	}

	// 5. Advance +60s and verify MFA over HTTP -> 200 with session_token.
	now = now.Add(60 * time.Second)
	loginCode, err := totp.GenerateCode(secret, now)
	if err != nil {
		t.Fatalf("GenerateCode login: %v", err)
	}
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/admin/auth/mfa/verify",
		bytes.NewBufferString(fmt.Sprintf(`{"auth_tx_id":%q,"code":%q}`, loginResp.Data.AuthTxID, loginCode)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 mfa verify, got %d: %s", w.Code, w.Body.String())
	}
	var mfaResp struct {
		Data struct {
			SessionToken string `json:"session_token"`
		} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &mfaResp); err != nil || mfaResp.Data.SessionToken == "" {
		t.Fatalf("missing session_token: %s", w.Body.String())
	}

	// 6. Authenticated GET /api/v1/admin/me -> 200.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/api/v1/admin/me", nil)
	req.Header.Set("Authorization", "Bearer "+mfaResp.Data.SessionToken)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 authenticated /admin/me, got %d: %s", w.Code, w.Body.String())
	}
}
