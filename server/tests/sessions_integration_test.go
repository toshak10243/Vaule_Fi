//go:build integration

package tests

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/middleware"
	"valufi/server/internal/platform/database"
	"valufi/server/internal/sessions"
	"valufi/server/internal/users"
)

func TestSessionsIntegration_RotationReplayConcurrencyAndIDOR(t *testing.T) {
	cfg := loadIntegrationConfig(t)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		t.Fatalf("connect disposable DB: %v", err)
	}
	defer pool.Close()

	now := time.Date(2026, 12, 21, 15, 0, 0, 0, time.UTC)
	var mu sync.Mutex
	clock := func() time.Time {
		mu.Lock()
		defer mu.Unlock()
		return now
	}

	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, clock, nil)

	const emailA = "p1c.alice@example.com"
	const emailB = "p1c.bob@example.com"
	t.Cleanup(func() {
		_, _ = pool.Exec(context.Background(), "DELETE FROM users WHERE email_normalized IN ($1, $2)", emailA, emailB)
	})

	regA, err := usersSvc.RegisterPending(ctx, users.RegisterInput{Name: "Alice", Email: emailA})
	if err != nil {
		t.Fatalf("register Alice: %v", err)
	}
	regB, err := usersSvc.RegisterPending(ctx, users.RegisterInput{Name: "Bob", Email: emailB})
	if err != nil {
		t.Fatalf("register Bob: %v", err)
	}

	tm, err := sessions.NewTokenManager([]byte("0123456789abcdef0123456789abcdef"), "valufi-api", "valufi-mobile", 15*time.Minute, clock)
	if err != nil {
		t.Fatalf("NewTokenManager: %v", err)
	}
	sessSvc := sessions.NewService(sessions.NewPostgresStore(pool), tm, sessions.DefaultPolicy(), clock, nil)

	// 1. Pending user CANNOT receive a session.
	if _, err := sessSvc.IssueSession(ctx, regA.User.ID, "install-a", "Pixel", "android"); err == nil {
		t.Fatalf("expected pending user to be denied session issuance")
	}

	userA, err := usersSvc.ActivatePending(ctx, regA.User.ID)
	if err != nil {
		t.Fatalf("activate Alice: %v", err)
	}
	userB, err := usersSvc.ActivatePending(ctx, regB.User.ID)
	if err != nil {
		t.Fatalf("activate Bob: %v", err)
	}

	// 2. Active users receive session pairs; NO plaintext refresh token in PostgreSQL.
	pairA, err := sessSvc.IssueSession(ctx, userA.ID, "install-a", "Pixel", "android")
	if err != nil {
		t.Fatalf("issue Alice session: %v", err)
	}
	pairB, err := sessSvc.IssueSession(ctx, userB.ID, "install-b", "iPhone", "ios")
	if err != nil {
		t.Fatalf("issue Bob session: %v", err)
	}

	var storedDigest string
	if err := pool.QueryRow(ctx, "SELECT token_digest FROM refresh_sessions WHERE id = $1", pairA.SessionID).Scan(&storedDigest); err != nil {
		t.Fatalf("read stored digest: %v", err)
	}
	if storedDigest == pairA.RefreshToken || len(storedDigest) != 64 {
		t.Fatalf("refresh token must be stored as 64-char SHA-256 digest only")
	}

	// 3. HTTP middleware & cross-user IDOR protection.
	gin.SetMode(gin.TestMode)
	r := gin.New()
	authMW := middleware.RequireAuth(sessSvc)
	sessions.NewHandler(sessSvc).RegisterRoutes(r.Group("/api/v1"), authMW)

	unauthReq := httptest.NewRequest(http.MethodGet, "/api/v1/me/devices", nil)
	unauthRec := httptest.NewRecorder()
	r.ServeHTTP(unauthRec, unauthReq)
	if unauthRec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without bearer token, got %d", unauthRec.Code)
	}

	// Bob tries to revoke Alice's device -> must fail with 404.
	idorReq := httptest.NewRequest(http.MethodDelete, "/api/v1/me/devices/"+pairA.DeviceID, nil)
	idorReq.Header.Set("Authorization", "Bearer "+pairB.AccessToken)
	idorRec := httptest.NewRecorder()
	r.ServeHTTP(idorRec, idorReq)
	if idorRec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on cross-user device revoke, got %d", idorRec.Code)
	}

	// 4. Refresh rotation succeeds; replaying old token revokes ENTIRE family!
	rotated, err := sessSvc.Refresh(ctx, pairA.RefreshToken)
	if err != nil {
		t.Fatalf("refresh failed: %v", err)
	}
	if rotated.RefreshToken == pairA.RefreshToken || rotated.SessionID == pairA.SessionID {
		t.Fatalf("refresh must rotate token and session ID")
	}

	// Replay old rotated token -> ErrSessionRevoked AND revokes newest token too!
	if _, err := sessSvc.Refresh(ctx, pairA.RefreshToken); err == nil {
		t.Fatalf("expected replay of rotated refresh token to fail")
	}
	if _, err := sessSvc.Refresh(ctx, rotated.RefreshToken); err == nil {
		t.Fatalf("expected entire family to be revoked after reuse detection")
	}

	// 5. Concurrent refresh on Bob's single valid token: EXACTLY 1 wins!
	const workers = 6
	var wg sync.WaitGroup
	wins := make(chan bool, workers)
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if _, err := sessSvc.Refresh(ctx, pairB.RefreshToken); err == nil {
				wins <- true
			}
		}()
	}
	wg.Wait()
	close(wins)
	if len(wins) != 1 {
		t.Fatalf("expected exactly 1 concurrent refresh winner, got %d", len(wins))
	}

	// 6. Disabled account cannot refresh or keep active session family.
	pairA2, err := sessSvc.IssueSession(ctx, userA.ID, "install-a", "Pixel", "android")
	if err != nil {
		t.Fatalf("re-issue Alice session: %v", err)
	}
	if _, err := pool.Exec(ctx, "UPDATE users SET status = 'disabled' WHERE id = $1", userA.ID); err != nil {
		t.Fatalf("disable Alice: %v", err)
	}
	if _, err := sessSvc.Refresh(ctx, pairA2.RefreshToken); err == nil {
		t.Fatalf("expected disabled user refresh to fail")
	}

	// Logout endpoint smoke test on valid remaining token for Bob (using HTTP).
	pairB2, err := sessSvc.IssueSession(ctx, userB.ID, "install-b", "iPhone", "ios")
	if err != nil {
		t.Fatalf("re-issue Bob session: %v", err)
	}
	logoutReq := httptest.NewRequest(http.MethodPost, "/api/v1/auth/logout", strings.NewReader("{}"))
	logoutReq.Header.Set("Authorization", "Bearer "+pairB2.AccessToken)
	logoutRec := httptest.NewRecorder()
	r.ServeHTTP(logoutRec, logoutReq)
	if logoutRec.Code != http.StatusOK {
		t.Fatalf("expected 200 on logout, got %d", logoutRec.Code)
	}
}
