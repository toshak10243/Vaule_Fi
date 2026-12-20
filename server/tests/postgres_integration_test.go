//go:build integration

package tests

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	db "valufi/server/db/generated"
	"valufi/server/internal/config"
	"valufi/server/internal/platform/database"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
)

func loadIntegrationConfig(t *testing.T) config.Config {
	t.Helper()

	dsn := strings.TrimSpace(os.Getenv("TEST_DATABASE_URL"))
	if dsn == "" {
		t.Skip("TEST_DATABASE_URL is not set; skipping PostgreSQL integration tests")
	}

	cfg, err := config.LoadFromLookup(func(key string) (string, bool) {
		switch key {
		case "APP_ENV":
			return config.EnvTest, true
		case "DATABASE_URL":
			return dsn, true
		case "LOG_LEVEL":
			return "error", true
		default:
			return "", false
		}
	})
	if err != nil {
		t.Fatalf("failed to build integration test config: %v", err)
	}
	return cfg
}

func TestPostgresIntegration_ReadinessAndSQLCBaseline(t *testing.T) {
	cfg := loadIntegrationConfig(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		t.Fatalf("failed to connect to disposable test database: %v", err)
	}
	defer pool.Close()

	// 1. Verify /health/ready against real PostgreSQL pool.
	logger := logging.New(cfg.AppEnv, cfg.LogLevel)
	router := server.NewRouter(cfg, logger, pool)

	req := httptest.NewRequest(http.MethodGet, "/health/ready", nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected /health/ready 200, got %d: %s", rec.Code, rec.Body.String())
	}

	// 2. Verify sqlc-generated pgx/v5 queries against baseline schema.
	queries := db.New(pool)
	const testKey = "integration_smoke_key"
	t.Cleanup(func() {
		cleanupCtx, cleanupCancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cleanupCancel()
		_ = queries.DeleteServiceMetadata(cleanupCtx, testKey)
	})

	row, err := queries.UpsertServiceMetadata(ctx, db.UpsertServiceMetadataParams{
		Key:   testKey,
		Value: "v1",
	})
	if err != nil {
		t.Fatalf("UpsertServiceMetadata failed: %v", err)
	}
	if row.Key != testKey || row.Value != "v1" {
		t.Fatalf("unexpected inserted row: %+v", row)
	}

	fetched, err := queries.GetServiceMetadata(ctx, testKey)
	if err != nil {
		t.Fatalf("GetServiceMetadata failed: %v", err)
	}
	if fetched.Value != "v1" {
		t.Fatalf("expected value v1, got %q", fetched.Value)
	}

	// Update via conflict path.
	updated, err := queries.UpsertServiceMetadata(ctx, db.UpsertServiceMetadataParams{
		Key:   testKey,
		Value: "v2",
	})
	if err != nil {
		t.Fatalf("UpsertServiceMetadata update failed: %v", err)
	}
	if updated.Value != "v2" {
		t.Fatalf("expected updated value v2, got %q", updated.Value)
	}

	// 3. Verify CHECK constraint rejects empty/whitespace key.
	_, err = queries.UpsertServiceMetadata(ctx, db.UpsertServiceMetadataParams{
		Key:   "   ",
		Value: "invalid",
	})
	if err == nil {
		t.Fatalf("expected CHECK constraint error for whitespace-only key, got nil")
	}

	if err := queries.DeleteServiceMetadata(ctx, testKey); err != nil {
		t.Fatalf("DeleteServiceMetadata failed: %v", err)
	}
}
