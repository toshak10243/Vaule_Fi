//go:build integration

package tests

import (
	"context"
	"errors"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"valufi/server/internal/auth"
	"valufi/server/internal/email"
	"valufi/server/internal/otp"
	"valufi/server/internal/users"
	"valufi/server/internal/webauthn"
)

func TestAuthIntegration_AtomicEnrollmentRollbackAndRetry(t *testing.T) {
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

	otpGen, err := otp.NewGenerator([]byte("0123456789abcdef0123456789abcdef"), 6)
	if err != nil {
		t.Fatalf("otp.NewGenerator: %v", err)
	}
	sender := email.NewFakeSender()
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, nil, nil)
	authStore := auth.NewPostgresStore(pool)
	signupSvc := auth.NewSignupService(usersSvc, authStore, otpGen, sender, auth.DefaultPolicy(), nil, nil)

	testEmail := fmt.Sprintf("atomic-%d@example.com", time.Now().UnixNano())
	startRes, err := signupSvc.StartSignup(ctx, users.RegisterInput{Email: testEmail, Name: "Atomic User"}, "127.0.0.1")
	if err != nil {
		t.Fatalf("StartSignup: %v", err)
	}
	msgs := sender.Messages()
	if len(msgs) != 1 || len(msgs[0].Code) != 6 {
		t.Fatalf("expected 1 captured OTP message")
	}
	code := msgs[0].Code

	// 1. Inject enrollment persistence failure inside the active transaction.
	signupSvc.SetEnrollmentIssuer(func(ctx context.Context, tx auth.Tx, userID string, now time.Time) (string, error) {
		return "", errors.New("injected enrollment db failure")
	})
	if _, err := signupSvc.VerifyEmail(ctx, startRes.ChallengeID, code); !errors.Is(err, auth.ErrStore) {
		t.Fatalf("expected auth.ErrStore on injected failure, got %v", err)
	}

	// Assert full rollback in PostgreSQL.
	var status string
	if err := pool.QueryRow(ctx, `SELECT status FROM users WHERE email_normalized = $1`, testEmail).Scan(&status); err != nil {
		t.Fatalf("query user status: %v", err)
	}
	if status != "pending_verification" {
		t.Fatalf("expected user status rolled back to 'pending_verification', got %q", status)
	}
	var consumed bool
	if err := pool.QueryRow(ctx, `SELECT consumed_at IS NOT NULL FROM verification_challenges WHERE id = $1`, startRes.ChallengeID).Scan(&consumed); err != nil {
		t.Fatalf("query challenge consumed: %v", err)
	}
	if consumed {
		t.Fatalf("expected OTP challenge consumption rolled back")
	}
	var enrollCount int
	if err := pool.QueryRow(ctx, `SELECT COUNT(*) FROM passkey_enrollment_authorizations`).Scan(&enrollCount); err != nil {
		t.Fatalf("query enrollment count: %v", err)
	}
	if enrollCount != 0 {
		t.Fatalf("expected 0 enrollment authorizations after rollback, got %d", enrollCount)
	}

	// 2. Retry with working transaction-scoped enrollment issuer -> succeeds atomically.
	signupSvc.SetEnrollmentIssuer(func(ctx context.Context, tx auth.Tx, userID string, now time.Time) (string, error) {
		rawTok, digestHex, err := webauthn.GenerateEnrollmentToken()
		if err != nil {
			return "", err
		}
		if err := tx.SaveEnrollmentAuthorization(ctx, userID, "initial_passkey_enrollment", digestHex, now.Add(webauthn.DefaultEnrollmentAuthTTL)); err != nil {
			return "", err
		}
		return rawTok, nil
	})
	res, err := signupSvc.VerifyEmail(ctx, startRes.ChallengeID, code)
	if err != nil || !res.Verified || res.Status != "active" || res.EnrollmentToken == "" {
		t.Fatalf("expected retry VerifyEmail to succeed with enrollment token, got %+v err=%v", res, err)
	}
	if err := pool.QueryRow(ctx, `SELECT COUNT(*) FROM passkey_enrollment_authorizations`).Scan(&enrollCount); err != nil {
		t.Fatalf("query enrollment count after retry: %v", err)
	}
	if enrollCount != 1 {
		t.Fatalf("expected exactly 1 persisted enrollment authorization, got %d", enrollCount)
	}
}
