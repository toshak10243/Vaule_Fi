package logging

import (
	"bytes"
	"log/slog"
	"strings"
	"testing"
)

func TestNewWithWriter_RedactsSensitiveKeys(t *testing.T) {
	var buf bytes.Buffer
	logger := NewWithWriter(&buf, "production", "info")

	logger.Info("auth_attempt",
		slog.String("request_id", "abc123"),
		slog.String("password", "hunter2"),
		slog.String("database_url", "postgres://u:secretpw@localhost:5432/db"),
		slog.String("authorization", "Bearer tok_xyz"),
		slog.String("otp", "654321"),
		slog.String("pin", "123456"),
		slog.String("cvv", "999"),
		slog.String("card_pan", "4111111111111111"),
	)

	out := buf.String()
	forbidden := []string{"hunter2", "secretpw", "tok_xyz", "654321", "123456", "999", "4111111111111111"}
	for _, secret := range forbidden {
		if strings.Contains(out, secret) {
			t.Fatalf("log output leaked sensitive value %q: %s", secret, out)
		}
	}
	if !strings.Contains(out, "abc123") {
		t.Fatalf("expected non-sensitive request_id to be preserved: %s", out)
	}
	if !strings.Contains(out, "[REDACTED]") {
		t.Fatalf("expected [REDACTED] placeholder in log output: %s", out)
	}
}
