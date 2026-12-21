package adminauth

import (
	"testing"
	"time"

	"github.com/pquerna/otp/totp"
)

func TestTOTPEnrollValidateAndEncryptRoundtrip(t *testing.T) {
	secret, uri, err := GenerateTOTPSecret("admin@valufi.example")
	if err != nil {
		t.Fatalf("GenerateTOTPSecret failed: %v", err)
	}
	if secret == "" || uri == "" {
		t.Fatalf("expected non-empty secret and otpauth URI")
	}

	now := time.Date(2026, 12, 21, 9, 0, 0, 0, time.UTC)
	code, err := totp.GenerateCode(secret, now)
	if err != nil {
		t.Fatalf("GenerateCode failed: %v", err)
	}
	if !ValidateTOTPCode(code, secret, now) {
		t.Fatalf("expected generated TOTP code to validate")
	}
	if ValidateTOTPCode("000000", secret, now) && code != "000000" {
		t.Fatalf("expected invalid TOTP code to be rejected")
	}

	key := []byte("0123456789abcdef0123456789abcdef")
	enc, err := EncryptTOTPSecret(key, secret)
	if err != nil {
		t.Fatalf("EncryptTOTPSecret failed: %v", err)
	}
	if enc == secret {
		t.Fatalf("encrypted secret must not match plaintext")
	}
	dec, err := DecryptTOTPSecret(key, enc)
	if err != nil || dec != secret {
		t.Fatalf("DecryptTOTPSecret roundtrip failed: err=%v", err)
	}

	wrongKey := []byte("fedcba9876543210fedcba9876543210")
	if _, err := DecryptTOTPSecret(wrongKey, enc); err == nil {
		t.Fatalf("expected wrong key decryption to fail")
	}
	if _, err := EncryptTOTPSecret([]byte("short"), secret); err != ErrInvalidTOTPKey {
		t.Fatalf("expected ErrInvalidTOTPKey for short key, got %v", err)
	}
}
