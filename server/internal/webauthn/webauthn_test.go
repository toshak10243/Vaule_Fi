package webauthn

import (
	"testing"
)

func TestConfigValidationAndEnrollmentToken(t *testing.T) {
	valid := Config{
		RPDisplayName: "ValuFi",
		RPID:          "localhost",
		RPOrigins:     []string{"http://localhost:8081"},
	}
	if _, err := NewEngine(valid); err != nil {
		t.Fatalf("expected valid localhost config, got %v", err)
	}

	insecure := Config{
		RPDisplayName: "ValuFi",
		RPID:          "example.com",
		RPOrigins:     []string{"http://example.com"},
	}
	if err := insecure.Validate(); err == nil {
		t.Fatalf("expected non-localhost http origin to be rejected")
	}

	tok, digest, err := GenerateEnrollmentToken()
	if err != nil {
		t.Fatalf("GenerateEnrollmentToken failed: %v", err)
	}
	if len(digest) != 64 || digest == tok {
		t.Fatalf("expected 64-char SHA-256 digest distinct from raw token")
	}
}
