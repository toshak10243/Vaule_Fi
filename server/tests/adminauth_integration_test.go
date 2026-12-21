//go:build integration

package tests

import (
	"context"
	"fmt"
	"net/url"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pquerna/otp/totp"

	"valufi/server/internal/adminauth"
)

func TestAdminAuthIntegration_EncryptedTOTPReplayAndSessionLifecycle(t *testing.T) {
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

	var adminID string
	email := fmt.Sprintf("admin-%d@valufi.example", time.Now().UnixNano())
	if err := pool.QueryRow(ctx, `
		INSERT INTO admin_users (email, display_name, password_hash, role, status, mfa_required)
		VALUES ($1, 'Test Admin', '$argon2id$v=19$m=65536,t=3,p=2$AAAAAAAAAAAAAAAAAAAAAA$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'super_admin', 'active', TRUE)
		RETURNING id::text
	`, email).Scan(&adminID); err != nil {
		t.Fatalf("insert admin user: %v", err)
	}

	encKey := []byte("0123456789abcdef0123456789abcdef")
	now := time.Date(2026, 12, 21, 9, 0, 0, 0, time.UTC)
	svc := adminauth.NewService(pool, time.Hour, func() time.Time { return now })

	// 1. Begin TOTP enrollment and verify secret stored encrypted (not plaintext).
	uri, err := svc.BeginTOTPEnrollment(ctx, encKey, adminID, email)
	if err != nil {
		t.Fatalf("BeginTOTPEnrollment: %v", err)
	}
	u, _ := url.Parse(uri)
	secret := u.Query().Get("secret")
	if secret == "" {
		t.Fatalf("missing secret in otpauth URI")
	}
	var stored string
	if err := pool.QueryRow(ctx, `SELECT encrypted_secret FROM admin_totp_credentials WHERE admin_user_id = $1`, adminID).Scan(&stored); err != nil {
		t.Fatalf("read stored secret: %v", err)
	}
	if stored == secret {
		t.Fatalf("TOTP secret must not be stored in plaintext")
	}

	// 2. Confirm enrollment with a real TOTP code.
	code1, err := totp.GenerateCode(secret, now)
	if err != nil {
		t.Fatalf("GenerateCode: %v", err)
	}
	if err := svc.ConfirmTOTPEnrollment(ctx, encKey, adminID, code1); err != nil {
		t.Fatalf("ConfirmTOTPEnrollment: %v", err)
	}

	// 3. Create pending auth tx; replaying same time-step code MUST fail.
	var txID1 string
	if err := pool.QueryRow(ctx, `
		INSERT INTO admin_auth_transactions (admin_user_id, primary_verified_at, expires_at)
		VALUES ($1, $2, $3) RETURNING id::text
	`, adminID, now, now.Add(5*time.Minute)).Scan(&txID1); err != nil {
		t.Fatalf("insert auth tx 1: %v", err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID1, code1); err != adminauth.ErrTOTPReplayRejected {
		t.Fatalf("expected ErrTOTPReplayRejected on replayed TOTP code, got %v", err)
	}

	// 4. Advance clock by 2 steps (+60s); 6 concurrent requests with same valid code -> exactly 1 succeeds.
	now = now.Add(60 * time.Second)
	code2, err := totp.GenerateCode(secret, now)
	if err != nil {
		t.Fatalf("GenerateCode step+2: %v", err)
	}
	var wins int32
	var rawSession string
	var mu sync.Mutex
	var wg sync.WaitGroup
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			tok, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID1, code2)
			if err == nil && tok != "" {
				atomic.AddInt32(&wins, 1)
				mu.Lock()
				rawSession = tok
				mu.Unlock()
			}
		}()
	}
	wg.Wait()
	if wins != 1 || rawSession == "" {
		t.Fatalf("expected exactly 1 concurrent TOTP win, got %d", wins)
	}

	// 5. Validate issued admin session succeeds, and re-using consumed tx fails.
	p, err := svc.ValidateSession(ctx, rawSession)
	if err != nil || !p.MFAVerified || p.Role != adminauth.RoleSuperAdmin {
		t.Fatalf("ValidateSession failed: %+v err=%v", p, err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, txID1, code2); err != adminauth.ErrAuthTxExpired {
		t.Fatalf("expected ErrAuthTxExpired on consumed tx, got %v", err)
	}

	// 6. Expired auth transaction rejected.
	var expiredTxID string
	if err := pool.QueryRow(ctx, `
		INSERT INTO admin_auth_transactions (admin_user_id, primary_verified_at, expires_at)
		VALUES ($1, $2, $3) RETURNING id::text
	`, adminID, now.Add(-10*time.Minute), now.Add(-5*time.Minute)).Scan(&expiredTxID); err != nil {
		t.Fatalf("insert expired tx: %v", err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, expiredTxID, code2); err != adminauth.ErrAuthTxExpired {
		t.Fatalf("expected ErrAuthTxExpired on expired tx, got %v", err)
	}

	// 7. Invalid TOTP attempt increments and persists, hitting max_attempts.
	var attemptTxID string
	if err := pool.QueryRow(ctx, `
		INSERT INTO admin_auth_transactions (admin_user_id, primary_verified_at, max_attempts, expires_at)
		VALUES ($1, $2, 2, $3) RETURNING id::text
	`, adminID, now, now.Add(5*time.Minute)).Scan(&attemptTxID); err != nil {
		t.Fatalf("insert attempt tx: %v", err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, attemptTxID, "000000"); err != adminauth.ErrInvalidTOTPCode {
		t.Fatalf("expected ErrInvalidTOTPCode #1, got %v", err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, attemptTxID, "000000"); err != adminauth.ErrInvalidTOTPCode {
		t.Fatalf("expected ErrInvalidTOTPCode #2, got %v", err)
	}
	if _, err := svc.CompleteMFAAndIssueSession(ctx, encKey, attemptTxID, code2); err != adminauth.ErrAuthTxMaxAttempts {
		t.Fatalf("expected ErrAuthTxMaxAttempts after 2 failed attempts, got %v", err)
	}
}
