//go:build integration

package tests

import (
	"bytes"
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"valufi/server/internal/config"
	"valufi/server/internal/middleware"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/profiles"
	"valufi/server/internal/server"
	"valufi/server/internal/sessions"
	"valufi/server/internal/users"
)

func TestProfilesIntegration_CRUDReferralsAndHTTPAuth(t *testing.T) {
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

	// Create two active users.
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, nil, nil)

	regA, err := usersSvc.RegisterPending(ctx, users.RegisterInput{Email: fmt.Sprintf("profa-%d@example.com", time.Now().UnixNano()), Name: "Alice"})
	if err != nil {
		t.Fatalf("register user A: %v", err)
	}
	regB, err := usersSvc.RegisterPending(ctx, users.RegisterInput{Email: fmt.Sprintf("profb-%d@example.com", time.Now().UnixNano()), Name: "Bob"})
	if err != nil {
		t.Fatalf("register user B: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE users SET status = 'active', email_verified_at = NOW() WHERE id IN ($1, $2)`, regA.User.ID, regB.User.ID); err != nil {
		t.Fatalf("activate users: %v", err)
	}

	tm, err := sessions.NewTokenManager([]byte("0123456789abcdef0123456789abcdef"), sessions.DefaultIssuer, sessions.DefaultAudience, 15*time.Minute, nil)
	if err != nil {
		t.Fatalf("NewTokenManager: %v", err)
	}
	sessSvc := sessions.NewService(sessions.NewPostgresStore(pool), tm, sessions.DefaultPolicy(), nil, nil)
	pairA, err := sessSvc.IssueSession(ctx, regA.User.ID, "inst-a", "Pixel", "android")
	if err != nil {
		t.Fatalf("issue session A: %v", err)
	}
	pairB, err := sessSvc.IssueSession(ctx, regB.User.ID, "inst-b", "iPhone", "ios")
	if err != nil {
		t.Fatalf("issue session B: %v", err)
	}

	profRepo := profiles.NewPostgresRepository(pool)
	profSvc := profiles.NewService(profRepo, nil, nil)
	profHandler := profiles.NewHandler(profSvc)

	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAllModules(cfg, logging.New("test", "error"), pool, nil, nil, profHandler, middleware.RequireAuth(sessSvc))

	// 1. Unauthenticated request returns 401.
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/me/profile", nil)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 unauthenticated, got %d", w.Code)
	}

	// 2. Unknown JSON field rejected.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPatch, "/api/v1/me/profile", bytes.NewBufferString(`{"display_name":"Alice","status":"admin"}`))
	req.Header.Set("Authorization", "Bearer "+pairA.AccessToken)
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest && w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("expected 400/422 for unknown field, got %d", w.Code)
	}

	// 3. Profile update & fetch succeed.
	prof, err := profSvc.UpdateProfile(ctx, regA.User.ID, "Alice ValuFi")
	if err != nil || prof.DisplayName != "Alice ValuFi" {
		t.Fatalf("UpdateProfile failed: %+v err=%v", prof, err)
	}

	// 4. Preferences persistence.
	prefs, err := profSvc.UpdatePreferences(ctx, regA.User.ID, "en-IN", "inr", "UTC")
	if err != nil || prefs.PreferredCurrency != "INR" {
		t.Fatalf("UpdatePreferences failed: %+v err=%v", prefs, err)
	}

	// 5. Referral code uniqueness & self-referral rejection.
	refA, err := profSvc.EnsureReferralCode(ctx, regA.User.ID)
	if err != nil || len(refA.Code) != 8 {
		t.Fatalf("EnsureReferralCode A failed: %+v err=%v", refA, err)
	}
	if err := profSvc.AttributeReferral(ctx, regA.User.ID, refA.Code); err != profiles.ErrSelfReferral {
		t.Fatalf("expected ErrSelfReferral, got %v", err)
	}

	// 6. Concurrent referral attribution: 6 goroutines -> exactly 1 succeeds.
	var wins int32
	var wg sync.WaitGroup
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if err := profSvc.AttributeReferral(ctx, regB.User.ID, refA.Code); err == nil {
				atomic.AddInt32(&wins, 1)
			}
		}()
	}
	wg.Wait()
	if wins != 1 {
		t.Fatalf("expected exactly 1 concurrent attribution win, got %d", wins)
	}

	// 7. Duplicate attribution rejected.
	if err := profSvc.AttributeReferral(ctx, regB.User.ID, refA.Code); err != profiles.ErrAlreadyReferred {
		t.Fatalf("expected ErrAlreadyReferred, got %v", err)
	}

	// 8. Authenticated GET /api/v1/me/referral returns 200.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/api/v1/me/referral", nil)
	req.Header.Set("Authorization", "Bearer "+pairB.AccessToken)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on GET /me/referral, got %d", w.Code)
	}
}
