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
	"valufi/server/internal/server"
	"valufi/server/internal/sessions"
	"valufi/server/internal/users"
	wa "valufi/server/internal/webauthn"
)

func TestWebAuthnIntegration_RouterAndAtomicEnrollmentReplay(t *testing.T) {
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

	// Create an active user.
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, nil, nil)
	reg, err := usersSvc.RegisterPending(ctx, users.RegisterInput{
		Email: fmt.Sprintf("wa-%d@example.com", time.Now().UnixNano()),
		Name:  "WebAuthn User",
	})
	if err != nil {
		t.Fatalf("register user: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE users SET status = 'active', email_verified_at = NOW() WHERE id = $1`, reg.User.ID); err != nil {
		t.Fatalf("activate user: %v", err)
	}

	// Build real WebAuthn engine, store, session service, and router.
	waCfg := wa.Config{
		RPDisplayName: "ValuFi",
		RPID:          "localhost",
		RPOrigins:     []string{"http://localhost:8081"},
	}
	engine, err := wa.NewEngine(waCfg)
	if err != nil {
		t.Fatalf("wa.NewEngine: %v", err)
	}
	waStore := wa.NewPostgresStore(pool)

	tm, err := sessions.NewTokenManager([]byte("0123456789abcdef0123456789abcdef"), sessions.DefaultIssuer, sessions.DefaultAudience, 15*time.Minute, nil)
	if err != nil {
		t.Fatalf("NewTokenManager: %v", err)
	}
	sessSvc := sessions.NewService(sessions.NewPostgresStore(pool), tm, sessions.DefaultPolicy(), nil, nil)
	waSvc := wa.NewService(engine, waStore, sessSvc, waCfg, nil)
	waHandler := wa.NewHandler(waSvc)

	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithWebAuthn(cfg, logging.New("test", "error"), pool, nil, nil, waHandler, middleware.RequireAuth(sessSvc))

	// 1. Protected credential management rejects unauthenticated requests with 401.
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/me/passkeys", nil)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on GET /me/passkeys, got %d", w.Code)
	}

	// 2. Insert a single-use enrollment authorization digest and fire 6 concurrent BeginRegistration calls.
	rawTok, digestHex, err := wa.GenerateEnrollmentToken()
	if err != nil {
		t.Fatalf("GenerateEnrollmentToken: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO passkey_enrollment_authorizations (user_id, purpose, token_digest, expires_at)
		VALUES ($1, 'initial_passkey_enrollment', $2, $3)
	`, reg.User.ID, digestHex, time.Now().UTC().Add(10*time.Minute)); err != nil {
		t.Fatalf("insert enrollment auth: %v", err)
	}

	var wins int32
	var wg sync.WaitGroup
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			rw := httptest.NewRecorder()
			r := httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/register/begin",
				bytes.NewBufferString(fmt.Sprintf(`{"enrollment_token":%q}`, rawTok)))
			r.Header.Set("Content-Type", "application/json")
			router.ServeHTTP(rw, r)
			if rw.Code == http.StatusOK {
				atomic.AddInt32(&wins, 1)
			}
		}()
	}
	wg.Wait()
	if wins != 1 {
		t.Fatalf("expected exactly 1 concurrent BeginRegistration win, got %d", wins)
	}

	// 3. Replaying the same enrollment token must fail with 401.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/register/begin",
		bytes.NewBufferString(fmt.Sprintf(`{"enrollment_token":%q}`, rawTok)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on replayed enrollment token, got %d", w.Code)
	}

	// 4. BeginAuthentication succeeds and persists a challenge.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/begin", nil)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on login/begin, got %d", w.Code)
	}

	// 5. Unknown/replayed challenge on login/finish is rejected with 401.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/finish?challenge=nonexistent-challenge", bytes.NewBufferString(`{}`))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on invalid challenge, got %d", w.Code)
	}
}
