//go:build integration

package tests

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"valufi/server/internal/platform/database"
	"valufi/server/internal/users"
)

func TestUsersIntegration_RegistrationConstraintsAndConcurrency(t *testing.T) {
	cfg := loadIntegrationConfig(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		t.Fatalf("failed to connect to disposable test DB: %v", err)
	}
	defer pool.Close()

	repo := users.NewPostgresRepository(pool)
	fixed := time.Date(2026, 12, 21, 10, 0, 0, 0, time.UTC)
	svc := users.NewRegistrationService(repo, func() time.Time { return fixed }, nil)

	const testEmail = "p1a.concurrent+test@example.com"
	t.Cleanup(func() {
		_, _ = pool.Exec(context.Background(), "DELETE FROM users WHERE email_normalized = $1", testEmail)
	})

	// 1. Concurrent registrations for same email must create exactly 1 row.
	const workers = 8
	var wg sync.WaitGroup
	errs := make(chan error, workers)
	ids := make(chan string, workers)

	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			res, err := svc.RegisterPending(ctx, users.RegisterInput{
				Name:  "ValuFi Integration",
				Email: "P1A.Concurrent+Test@Example.com",
			})
			if err != nil {
				errs <- err
				return
			}
			ids <- res.User.ID
		}()
	}
	wg.Wait()
	close(errs)
	close(ids)

	for err := range errs {
		t.Fatalf("unexpected concurrent error: %v", err)
	}

	var firstID string
	for id := range ids {
		if firstID == "" {
			firstID = id
		} else if id != firstID {
			t.Fatalf("expected single shared user ID, got %q and %q", firstID, id)
		}
	}

	// 2. DB constraint must reject active status without email_verified_at.
	badID, err := users.NewUUIDv4()
	if err != nil {
		t.Fatalf("uuid failed: %v", err)
	}
	_, err = pool.Exec(ctx,
		`INSERT INTO users (id, email_normalized, name, status) VALUES ($1, $2, $3, 'active')`,
		badID, "bad.active@example.com", "Bad Active",
	)
	if err == nil {
		t.Fatalf("expected CHECK constraint failure for active user without email_verified_at")
	}

	// 3. Activation succeeds once and rejects repeat transition.
	activated, err := svc.ActivatePending(ctx, firstID)
	if err != nil {
		t.Fatalf("activation failed: %v", err)
	}
	if activated.Status != users.StatusActive || activated.EmailVerifiedAt == nil {
		t.Fatalf("expected active user with verified timestamp, got %+v", activated)
	}
	_, err = svc.ActivatePending(ctx, firstID)
	if !errors.Is(err, users.ErrInvalidTransition) {
		t.Fatalf("expected ErrInvalidTransition on repeat activation, got %v", err)
	}
}
