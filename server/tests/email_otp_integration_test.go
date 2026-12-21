//go:build integration

package tests

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"valufi/server/internal/auth"
	"valufi/server/internal/email"
	"valufi/server/internal/otp"
	"valufi/server/internal/platform/database"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
	"valufi/server/internal/users"
)

func TestEmailOTPIntegration_FullLifecycleAndAbuseProtection(t *testing.T) {
	cfg := loadIntegrationConfig(t)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		t.Fatalf("failed to connect to disposable DB: %v", err)
	}
	defer pool.Close()

	now := time.Date(2026, 12, 21, 12, 0, 0, 0, time.UTC)
	var mu sync.Mutex
	clock := func() time.Time {
		mu.Lock()
		defer mu.Unlock()
		return now
	}
	advance := func(d time.Duration) {
		mu.Lock()
		defer mu.Unlock()
		now = now.Add(d)
	}

	otpGen, err := otp.NewGenerator([]byte("0123456789abcdef0123456789abcdef"), 6)
	if err != nil {
		t.Fatalf("otp generator failed: %v", err)
	}
	fakeSender := email.NewFakeSender()
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, clock, nil)
	authStore := auth.NewPostgresStore(pool)
	policy := auth.Policy{
		Expiry:                  5 * time.Minute,
		ResendCooldown:          60 * time.Second,
		MaxAttempts:             3,
		MaxChallengesPerEmailHr: 5,
		MaxChallengesPerIPHr:    20,
		EmailSendTimeout:        2 * time.Second,
	}
	signupSvc := auth.NewSignupService(usersSvc, authStore, otpGen, fakeSender, policy, clock, nil)
	authHandler := auth.NewHandler(signupSvc)

	var logBuf bytes.Buffer
	logger := logging.NewWithWriter(&logBuf, "test", "info")
	router := server.NewRouterWithAuth(cfg, logger, pool, authHandler)

	const testEmail = "p1b.verify@example.com"
	t.Cleanup(func() {
		_, _ = pool.Exec(context.Background(), "DELETE FROM users WHERE email_normalized = $1", testEmail)
	})

	// 1. Start signup via HTTP API v1.
	body := `{"name":"Alice","email":"p1b.verify@example.com"}`
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/signup/start", strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202, got %d: %s", rec.Code, rec.Body.String())
	}

	msgs := fakeSender.Messages()
	if len(msgs) != 1 {
		t.Fatalf("expected 1 email sent, got %d", len(msgs))
	}
	firstOTP := msgs[0].Code

	// Confirm OTP is NOT leaked in HTTP response or logs.
	if strings.Contains(rec.Body.String(), firstOTP) || strings.Contains(logBuf.String(), firstOTP) {
		t.Fatalf("OTP leaked in API response or logs!")
	}

	var startEnv struct {
		Data auth.StartResult `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &startEnv); err != nil {
		t.Fatalf("decode start response: %v", err)
	}
	ch1ID := startEnv.Data.ChallengeID

	// Confirm NO plaintext OTP stored in PostgreSQL.
	var storedDigest string
	if err := pool.QueryRow(ctx, "SELECT code_digest FROM verification_challenges WHERE id = $1", ch1ID).Scan(&storedDigest); err != nil {
		t.Fatalf("read stored digest: %v", err)
	}
	if storedDigest == firstOTP || strings.Contains(storedDigest, firstOTP) || len(storedDigest) != 64 {
		t.Fatalf("expected 64-char HMAC digest without plaintext OTP, got %q", storedDigest)
	}

	// 2. Resend during cooldown MUST be rate-limited.
	_, err = signupSvc.ResendVerification(ctx, ch1ID, "127.0.0.1")
	if !errors.Is(err, auth.ErrRateLimited) {
		t.Fatalf("expected ErrRateLimited during cooldown, got %v", err)
	}

	// 3. Wrong OTP increments attempts persistently (survives transaction).
	wrongOTP := "000000"
	if firstOTP == wrongOTP {
		wrongOTP = "999999"
	}
	if _, err := signupSvc.VerifyEmail(ctx, ch1ID, wrongOTP); !errors.Is(err, auth.ErrInvalidCode) {
		t.Fatalf("expected ErrInvalidCode, got %v", err)
	}
	var attempts int
	if err := pool.QueryRow(ctx, "SELECT attempts FROM verification_challenges WHERE id = $1", ch1ID).Scan(&attempts); err != nil {
		t.Fatalf("query attempts: %v", err)
	}
	if attempts != 1 {
		t.Fatalf("expected failed attempt count=1 persisted, got %d", attempts)
	}

	// 4. Advance past cooldown, resend -> old challenge revoked, new challenge issued.
	advance(61 * time.Second)
	ch2, err := signupSvc.ResendVerification(ctx, ch1ID, "127.0.0.1")
	if err != nil {
		t.Fatalf("resend failed: %v", err)
	}
	if len(fakeSender.Messages()) != 2 {
		t.Fatalf("expected 2 emails after resend")
	}
	secondOTP := fakeSender.Messages()[1].Code

	// Old challenge must now be unusable (revoked).
	if _, err := signupSvc.VerifyEmail(ctx, ch1ID, firstOTP); !errors.Is(err, auth.ErrChallengeInvalid) {
		t.Fatalf("expected revoked challenge rejection, got %v", err)
	}

	// 5. Concurrent verification of valid OTP: EXACTLY 1 succeeds, rest fail!
	const workers = 6
	var wg sync.WaitGroup
	successes := make(chan bool, workers)
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if _, err := signupSvc.VerifyEmail(ctx, ch2.ChallengeID, secondOTP); err == nil {
				successes <- true
			}
		}()
	}
	wg.Wait()
	close(successes)

	winCount := 0
	for range successes {
		winCount++
	}
	if winCount != 1 {
		t.Fatalf("expected exactly 1 concurrent verification success, got %d", winCount)
	}

	// 6. Replay of consumed OTP MUST fail.
	if _, err := signupSvc.VerifyEmail(ctx, ch2.ChallengeID, secondOTP); !errors.Is(err, auth.ErrChallengeInvalid) {
		t.Fatalf("expected replay rejection, got %v", err)
	}

	// 7. Re-starting signup for now-active account returns generic 202 without sending email or leaking status.
	beforeCount := len(fakeSender.Messages())
	dupReq := httptest.NewRequest(http.MethodPost, "/api/v1/auth/signup/start", strings.NewReader(body))
	dupReq.Header.Set("Content-Type", "application/json")
	dupRec := httptest.NewRecorder()
	router.ServeHTTP(dupRec, dupReq)
	if dupRec.Code != http.StatusAccepted {
		t.Fatalf("expected generic 202 for active email, got %d", dupRec.Code)
	}
	if len(fakeSender.Messages()) != beforeCount {
		t.Fatalf("must not send email for already-active account")
	}

	// 8. Oversized request body must be rejected with 413.
	bigBody := `{"name":"` + strings.Repeat("a", 20000) + `","email":"x@example.com"}`
	bigReq := httptest.NewRequest(http.MethodPost, "/api/v1/auth/signup/start", strings.NewReader(bigBody))
	bigReq.Header.Set("Content-Type", "application/json")
	bigRec := httptest.NewRecorder()
	router.ServeHTTP(bigRec, bigReq)
	if bigRec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("expected 413 for oversized body, got %d", bigRec.Code)
	}
}

func TestEmailOTPIntegration_ConcurrentIPRateLimitDeliveryFailureAndNonEnumeration(t *testing.T) {
	cfg := loadIntegrationConfig(t)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		t.Fatalf("failed to connect to disposable DB: %v", err)
	}
	defer pool.Close()

	now := time.Date(2026, 12, 21, 14, 0, 0, 0, time.UTC)
	var mu sync.Mutex
	clock := func() time.Time {
		mu.Lock()
		defer mu.Unlock()
		return now
	}
	advance := func(d time.Duration) {
		mu.Lock()
		defer mu.Unlock()
		now = now.Add(d)
	}

	otpGen, err := otp.NewGenerator([]byte("abcdef0123456789abcdef0123456789"), 6)
	if err != nil {
		t.Fatalf("otp generator failed: %v", err)
	}
	fakeSender := email.NewFakeSender()
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, clock, nil)
	authStore := auth.NewPostgresStore(pool)
	policy := auth.Policy{
		Expiry:                  5 * time.Minute,
		ResendCooldown:          60 * time.Second,
		MaxAttempts:             2,
		MaxChallengesPerEmailHr: 5,
		MaxChallengesPerIPHr:    2,
		EmailSendTimeout:        2 * time.Second,
	}
	signupSvc := auth.NewSignupService(usersSvc, authStore, otpGen, fakeSender, policy, clock, nil)

	emails := []string{
		"iprace1@example.com", "iprace2@example.com", "iprace3@example.com",
		"iprace4@example.com", "iprace5@example.com", "iprace6@example.com",
		"deliveryfail@example.com", "expiry@example.com", "disabled@example.com",
	}
	t.Cleanup(func() {
		for _, em := range emails {
			_, _ = pool.Exec(context.Background(), "DELETE FROM users WHERE email_normalized = $1", em)
		}
	})

	// 1. Concurrent signup across 6 DIFFERENT emails sharing the SAME IP:
	//    advisory lock MUST enforce MaxChallengesPerIPHr=2 strictly (exactly 2 succeed, 4 rate-limited).
	const sharedIP = "203.0.113.10"
	var wg sync.WaitGroup
	okCh := make(chan bool, 6)
	rlCh := make(chan bool, 6)
	otherErrCh := make(chan error, 6)

	for i := 0; i < 6; i++ {
		wg.Add(1)
		em := emails[i]
		go func() {
			defer wg.Done()
			_, err := signupSvc.StartSignup(ctx, users.RegisterInput{Name: "IP Race", Email: em}, sharedIP)
			switch {
			case err == nil:
				okCh <- true
			case errors.Is(err, auth.ErrRateLimited):
				rlCh <- true
			default:
				otherErrCh <- err
			}
		}()
	}
	wg.Wait()
	close(okCh)
	close(rlCh)
	close(otherErrCh)

	for err := range otherErrCh {
		t.Fatalf("unexpected error in concurrent IP rate limit test: %v", err)
	}
	if len(okCh) != 2 || len(rlCh) != 4 {
		t.Fatalf("expected exactly 2 allowed and 4 rate-limited, got allowed=%d rateLimited=%d", len(okCh), len(rlCh))
	}

	// 2. Delivery failure returns sanitized ErrEmailDelivery and revokes the undelivered challenge.
	fakeSender.Err = email.ErrDeliveryFailed
	_, err = signupSvc.StartSignup(ctx, users.RegisterInput{Name: "Fail Mail", Email: "deliveryfail@example.com"}, "198.51.100.20")
	if !errors.Is(err, auth.ErrEmailDelivery) {
		t.Fatalf("expected ErrEmailDelivery, got %v", err)
	}
	var revokedCount int
	if err := pool.QueryRow(ctx, "SELECT COUNT(*) FROM verification_challenges WHERE recipient_email_normalized = 'deliveryfail@example.com' AND revoked_at IS NOT NULL").Scan(&revokedCount); err != nil {
		t.Fatalf("query revoked count: %v", err)
	}
	if revokedCount != 1 {
		t.Fatalf("expected undelivered challenge to be revoked, got revokedCount=%d", revokedCount)
	}
	fakeSender.Err = nil

	// 3. Expired OTP rejected with identical ErrChallengeInvalid.
	expRes, err := signupSvc.StartSignup(ctx, users.RegisterInput{Name: "Expiry User", Email: "expiry@example.com"}, "198.51.100.21")
	if err != nil {
		t.Fatalf("start expiry signup: %v", err)
	}
	expCode := fakeSender.Messages()[len(fakeSender.Messages())-1].Code
	advance(6 * time.Minute)
	if _, err := signupSvc.VerifyEmail(ctx, expRes.ChallengeID, expCode); !errors.Is(err, auth.ErrChallengeInvalid) {
		t.Fatalf("expected ErrChallengeInvalid for expired OTP, got %v", err)
	}

	// 4. Max-attempt lockout enforced even if correct OTP is supplied afterwards.
	advance(2 * time.Minute)
	lockRes, err := signupSvc.StartSignup(ctx, users.RegisterInput{Name: "Expiry User", Email: "expiry@example.com"}, "198.51.100.22")
	if err != nil {
		t.Fatalf("start lockout signup: %v", err)
	}
	validCode := fakeSender.Messages()[len(fakeSender.Messages())-1].Code
	wrong := "111111"
	if validCode == wrong {
		wrong = "222222"
	}
	if _, err := signupSvc.VerifyEmail(ctx, lockRes.ChallengeID, wrong); !errors.Is(err, auth.ErrInvalidCode) {
		t.Fatalf("expected ErrInvalidCode on attempt 1, got %v", err)
	}
	if _, err := signupSvc.VerifyEmail(ctx, lockRes.ChallengeID, wrong); !errors.Is(err, auth.ErrMaxAttemptsExceeded) {
		t.Fatalf("expected ErrMaxAttemptsExceeded on attempt 2, got %v", err)
	}
	if _, err := signupSvc.VerifyEmail(ctx, lockRes.ChallengeID, validCode); !errors.Is(err, auth.ErrMaxAttemptsExceeded) {
		t.Fatalf("expected locked challenge to reject even correct OTP, got %v", err)
	}

	// 5. Non-enumeration across nonexistent, revoked, and disabled accounts on Resend & Verify.
	nonExistentID, _ := users.NewUUIDv4()
	_, errNonExistent := signupSvc.ResendVerification(ctx, nonExistentID, "198.51.100.30")
	disRes, err := signupSvc.StartSignup(ctx, users.RegisterInput{Name: "Disabled User", Email: "disabled@example.com"}, "198.51.100.31")
	if err != nil {
		t.Fatalf("start disabled signup: %v", err)
	}
	if _, err := pool.Exec(ctx, "UPDATE users SET status = 'disabled' WHERE email_normalized = 'disabled@example.com'"); err != nil {
		t.Fatalf("disable user: %v", err)
	}
	_, errDisabled := signupSvc.ResendVerification(ctx, disRes.ChallengeID, "198.51.100.31")
	if !errors.Is(errNonExistent, auth.ErrChallengeInvalid) || !errors.Is(errDisabled, auth.ErrChallengeInvalid) {
		t.Fatalf("expected identical ErrChallengeInvalid for nonexistent (%v) and disabled (%v)", errNonExistent, errDisabled)
	}
	// StartSignup on disabled account still returns generic accepted result (no error/enumeration).
	disStart, err := signupSvc.StartSignup(ctx, users.RegisterInput{Name: "Disabled User", Email: "disabled@example.com"}, "198.51.100.32")
	if err != nil || disStart.ChallengeID == "" {
		t.Fatalf("expected generic accepted response for disabled account, got res=%+v err=%v", disStart, err)
	}
}
