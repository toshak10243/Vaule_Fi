package server_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/config"
	"valufi/server/internal/httpx"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
)

type stubPinger struct {
	err   error
	delay time.Duration
}

func (s stubPinger) Ping(ctx context.Context) error {
	if s.delay > 0 {
		select {
		case <-time.After(s.delay):
		case <-ctx.Done():
			return ctx.Err()
		}
	}
	return s.err
}

func testConfig() config.Config {
	return config.Config{
		AppName:         "ValuFi API Test",
		AppEnv:          config.EnvTest,
		GinMode:         "test",
		Port:            8080,
		LogLevel:        "error",
		DatabaseURL:     "postgres://u:p@127.0.0.1:5432/valufi_test",
		DBHealthTimeout: 50 * time.Millisecond,
	}
}

func TestHealthLiveEndpoints(t *testing.T) {
	var logBuf bytes.Buffer
	logger := logging.NewWithWriter(&logBuf, "test", "info")
	router := server.NewRouter(testConfig(), logger, stubPinger{})

	for _, path := range []string{"/health/live", "/api/v1/health/live"} {
		t.Run(path, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodGet, path, nil)
			req.Header.Set(httpx.RequestIDHeader, "test-req-123")
			rec := httptest.NewRecorder()

			router.ServeHTTP(rec, req)

			if rec.Code != http.StatusOK {
				t.Fatalf("expected 200, got %d: %s", rec.Code, rec.Body.String())
			}
			if got := rec.Header().Get(httpx.RequestIDHeader); got != "test-req-123" {
				t.Fatalf("expected echoed request id test-req-123, got %q", got)
			}
			if got := rec.Header().Get("X-Content-Type-Options"); got != "nosniff" {
				t.Fatalf("expected nosniff header, got %q", got)
			}

			var body httpx.SuccessResponse
			if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
				t.Fatalf("failed to decode JSON response: %v", err)
			}
			if body.Meta.RequestID != "test-req-123" {
				t.Fatalf("expected meta.request_id test-req-123, got %q", body.Meta.RequestID)
			}
		})
	}
}

func TestHealthReadyEndpoints(t *testing.T) {
	t.Run("healthy database returns 200", func(t *testing.T) {
		var logBuf bytes.Buffer
		logger := logging.NewWithWriter(&logBuf, "test", "info")
		router := server.NewRouter(testConfig(), logger, stubPinger{})

		req := httptest.NewRequest(http.MethodGet, "/health/ready", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200, got %d: %s", rec.Code, rec.Body.String())
		}
		if !strings.Contains(rec.Body.String(), `"database":"ok"`) {
			t.Fatalf("expected database ok in response, got %s", rec.Body.String())
		}
	})

	t.Run("failing database returns sanitized 503", func(t *testing.T) {
		var logBuf bytes.Buffer
		logger := logging.NewWithWriter(&logBuf, "test", "info")
		router := server.NewRouter(testConfig(), logger, stubPinger{err: errors.New("pq: password authentication failed for supersecret")})

		req := httptest.NewRequest(http.MethodGet, "/api/v1/health/ready", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusServiceUnavailable {
			t.Fatalf("expected 503, got %d: %s", rec.Code, rec.Body.String())
		}
		if strings.Contains(rec.Body.String(), "supersecret") || strings.Contains(rec.Body.String(), "authentication failed") {
			t.Fatalf("readiness response leaked internal DB error: %s", rec.Body.String())
		}

		var body httpx.ErrorResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("failed to decode error JSON: %v", err)
		}
		if body.Error.Code != httpx.CodeServiceUnavailable {
			t.Fatalf("expected code %q, got %q", httpx.CodeServiceUnavailable, body.Error.Code)
		}
	})

	t.Run("timed out database returns 503", func(t *testing.T) {
		var logBuf bytes.Buffer
		logger := logging.NewWithWriter(&logBuf, "test", "info")
		router := server.NewRouter(testConfig(), logger, stubPinger{delay: 200 * time.Millisecond})

		req := httptest.NewRequest(http.MethodGet, "/health/ready", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusServiceUnavailable {
			t.Fatalf("expected 503 on timeout, got %d: %s", rec.Code, rec.Body.String())
		}
	})

	t.Run("nil pinger returns 503", func(t *testing.T) {
		var logBuf bytes.Buffer
		logger := logging.NewWithWriter(&logBuf, "test", "info")
		router := server.NewRouter(testConfig(), logger, nil)

		req := httptest.NewRequest(http.MethodGet, "/health/ready", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusServiceUnavailable {
			t.Fatalf("expected 503 for nil pinger, got %d", rec.Code)
		}
	})
}

func TestCentralizedErrorResponsesAndRecovery(t *testing.T) {
	var logBuf bytes.Buffer
	logger := logging.NewWithWriter(&logBuf, "test", "info")
	router := server.NewRouter(testConfig(), logger, stubPinger{})
	router.GET("/boom", func(c *gin.Context) {
		panic("sensitive internal stack detail")
	})

	t.Run("404 uses standard envelope", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/does-not-exist?token=secretquery", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusNotFound {
			t.Fatalf("expected 404, got %d", rec.Code)
		}
		if strings.Contains(logBuf.String(), "secretquery") {
			t.Fatalf("access log leaked query string: %s", logBuf.String())
		}
		var body httpx.ErrorResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("failed to decode 404 JSON: %v", err)
		}
		if body.Error.Code != httpx.CodeNotFound || body.Meta.RequestID == "" {
			t.Fatalf("unexpected 404 envelope: %+v", body)
		}
	})

	t.Run("405 uses standard envelope", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodPost, "/health/live", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusMethodNotAllowed {
			t.Fatalf("expected 405, got %d", rec.Code)
		}
		var body httpx.ErrorResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("failed to decode 405 JSON: %v", err)
		}
		if body.Error.Code != httpx.CodeMethodNotAllowed {
			t.Fatalf("expected %q, got %q", httpx.CodeMethodNotAllowed, body.Error.Code)
		}
	})

	t.Run("panic returns safe 500 without leaking details", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/boom", nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)

		if rec.Code != http.StatusInternalServerError {
			t.Fatalf("expected 500, got %d", rec.Code)
		}
		if strings.Contains(rec.Body.String(), "sensitive internal stack detail") {
			t.Fatalf("panic response leaked detail: %s", rec.Body.String())
		}
		var body httpx.ErrorResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("failed to decode 500 JSON: %v", err)
		}
		if body.Error.Code != httpx.CodeInternalError {
			t.Fatalf("expected %q, got %q", httpx.CodeInternalError, body.Error.Code)
		}
	})
}
