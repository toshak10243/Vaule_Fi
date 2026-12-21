package otp

import (
	"testing"
)

func TestGenerator_GenerateAndFormat(t *testing.T) {
	secret := []byte("0123456789abcdef0123456789abcdef")
	gen, err := NewGenerator(secret, 6)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	for i := 0; i < 50; i++ {
		code, err := gen.Generate()
		if err != nil {
			t.Fatalf("generate failed: %v", err)
		}
		if !gen.IsValidFormat(code) {
			t.Fatalf("generated invalid OTP format: %q", code)
		}
	}

	if gen.IsValidFormat("12345") || gen.IsValidFormat("12345a") || gen.IsValidFormat("1234567") {
		t.Fatalf("expected invalid format checks to fail")
	}
}

func TestGenerator_HMACDomainBindingAndConstantTimeVerify(t *testing.T) {
	secret := []byte("0123456789abcdef0123456789abcdef")
	gen, err := NewGenerator(secret, 6)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	digest := gen.Digest("ch-1", PurposeSignupEmailVerification, "alice@example.com", "123456")
	if len(digest) != 64 || digest == "123456" {
		t.Fatalf("expected 64-char hex HMAC digest, got %q", digest)
	}

	if !gen.Verify(digest, "ch-1", PurposeSignupEmailVerification, "alice@example.com", "123456") {
		t.Fatalf("expected valid HMAC verification")
	}
	// Wrong code
	if gen.Verify(digest, "ch-1", PurposeSignupEmailVerification, "alice@example.com", "654321") {
		t.Fatalf("expected wrong code rejection")
	}
	// Wrong challenge ID
	if gen.Verify(digest, "ch-2", PurposeSignupEmailVerification, "alice@example.com", "123456") {
		t.Fatalf("expected wrong challenge ID rejection")
	}
	// Wrong purpose
	if gen.Verify(digest, "ch-1", "other_purpose", "alice@example.com", "123456") {
		t.Fatalf("expected wrong purpose rejection")
	}
	// Wrong recipient
	if gen.Verify(digest, "ch-1", PurposeSignupEmailVerification, "bob@example.com", "123456") {
		t.Fatalf("expected wrong recipient rejection")
	}
}

func TestNewGenerator_RejectsWeakSecretAndInvalidLength(t *testing.T) {
	if _, err := NewGenerator([]byte("short"), 6); err == nil {
		t.Fatalf("expected error for weak secret")
	}
	if _, err := NewGenerator([]byte("0123456789abcdef0123456789abcdef"), 4); err == nil {
		t.Fatalf("expected error for short OTP length")
	}
}
