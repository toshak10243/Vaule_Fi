package users

import (
	"context"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"
)

type memRepo struct {
	mu      sync.Mutex
	byID    map[string]User
	byEmail map[string]string
}

func newMemRepo() *memRepo {
	return &memRepo{
		byID:    map[string]User{},
		byEmail: map[string]string{},
	}
}

func (m *memRepo) CreatePending(_ context.Context, id, emailNormalized, name string, nowUTC time.Time) (User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, exists := m.byEmail[emailNormalized]; exists {
		return User{}, ErrEmailAlreadyExists
	}
	u := User{
		ID:              id,
		EmailNormalized: emailNormalized,
		Name:            name,
		Status:          StatusPendingVerification,
		CreatedAt:       nowUTC,
		UpdatedAt:       nowUTC,
	}
	m.byID[id] = u
	m.byEmail[emailNormalized] = id
	return u, nil
}

func (m *memRepo) GetByID(_ context.Context, id string) (User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.byID[id]
	if !ok {
		return User{}, ErrNotFound
	}
	return u, nil
}

func (m *memRepo) GetByEmailNormalized(_ context.Context, emailNormalized string) (User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	id, ok := m.byEmail[emailNormalized]
	if !ok {
		return User{}, ErrNotFound
	}
	return m.byID[id], nil
}

func (m *memRepo) ActivatePending(_ context.Context, id string, verifiedAtUTC time.Time) (User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.byID[id]
	if !ok || u.Status != StatusPendingVerification {
		return User{}, ErrInvalidTransition
	}
	t := verifiedAtUTC
	u.Status = StatusActive
	u.EmailVerifiedAt = &t
	u.UpdatedAt = t
	m.byID[id] = u
	return u, nil
}

func TestNormalizeEmail_PreservesDotsAndPlusTags(t *testing.T) {
	got, err := NormalizeEmail("  Alice.Smith+ValuFi@Example.COM ")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if got != "alice.smith+valufi@example.com" {
		t.Fatalf("expected dot and plus preserved and lowercased, got %q", got)
	}

	for _, bad := range []string{"", "not-an-email", "a@b", "a@.example.com", "a@example.com.", "a b@example.com", "Alice <a@example.com>"} {
		if _, err := NormalizeEmail(bad); err == nil {
			t.Fatalf("expected error for invalid email %q", bad)
		}
	}
}

func TestNormalizeName_Validation(t *testing.T) {
	got, err := NormalizeName("  Toshak Sharma  ")
	if err != nil || got != "Toshak Sharma" {
		t.Fatalf("expected trimmed name, got %q err=%v", got, err)
	}
	for _, bad := range []string{"", "   ", "bad\nname", strings.Repeat("a", 121)} {
		if _, err := NormalizeName(bad); err == nil {
			t.Fatalf("expected error for invalid name %q", bad)
		}
	}
}

func TestRegistrationService_PendingDuplicateAndActivation(t *testing.T) {
	repo := newMemRepo()
	fixed := time.Date(2026, 12, 21, 10, 0, 0, 0, time.UTC)
	svc := NewRegistrationService(repo, func() time.Time { return fixed }, nil)

	res1, err := svc.RegisterPending(context.Background(), RegisterInput{
		Name:  "Alice",
		Email: "Alice@Example.com",
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !res1.Created || res1.User.Status != StatusPendingVerification || res1.User.EmailVerifiedAt != nil {
		t.Fatalf("expected new pending unverified user, got %+v", res1)
	}

	// Duplicate pending registration returns existing pending user without activating.
	res2, err := svc.RegisterPending(context.Background(), RegisterInput{
		Name:  "Alice Duplicate",
		Email: "alice@example.com",
	})
	if err != nil {
		t.Fatalf("expected safe pending reuse, got %v", err)
	}
	if res2.Created || res2.User.ID != res1.User.ID || res2.User.Status != StatusPendingVerification {
		t.Fatalf("expected existing pending user, got %+v", res2)
	}

	// Explicit activation transitions pending -> active.
	activated, err := svc.ActivatePending(context.Background(), res1.User.ID)
	if err != nil {
		t.Fatalf("unexpected activation error: %v", err)
	}
	if activated.Status != StatusActive || activated.EmailVerifiedAt == nil {
		t.Fatalf("expected active verified user, got %+v", activated)
	}

	// Duplicate registration against active account fails without leaking email PII.
	_, err = svc.RegisterPending(context.Background(), RegisterInput{
		Name:  "Alice Again",
		Email: "alice@example.com",
	})
	if !errors.Is(err, ErrEmailAlreadyExists) {
		t.Fatalf("expected ErrEmailAlreadyExists, got %v", err)
	}
	if strings.Contains(strings.ToLower(err.Error()), "alice@example.com") {
		t.Fatalf("error leaked email PII: %v", err)
	}
}

func TestRegistrationService_ConcurrentDuplicates(t *testing.T) {
	repo := newMemRepo()
	svc := NewRegistrationService(repo, func() time.Time { return time.Now().UTC() }, nil)

	const workers = 10
	var wg sync.WaitGroup
	errs := make(chan error, workers)
	createdCount := make(chan bool, workers)

	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			res, err := svc.RegisterPending(context.Background(), RegisterInput{
				Name:  "Concurrent User",
				Email: "race@example.com",
			})
			if err != nil {
				errs <- err
				return
			}
			createdCount <- res.Created
		}()
	}
	wg.Wait()
	close(errs)
	close(createdCount)

	for err := range errs {
		t.Fatalf("unexpected concurrent registration error: %v", err)
	}
	created := 0
	for c := range createdCount {
		if c {
			created++
		}
	}
	if created != 1 {
		t.Fatalf("expected exactly 1 newly created pending user, got %d", created)
	}
}
