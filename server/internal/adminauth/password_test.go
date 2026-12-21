package adminauth

import (
	"strings"
	"testing"
)

func TestArgon2idPasswordHashAndVerify(t *testing.T) {
	const pw = "Correct-Horse-Battery-Staple-99!"
	h1, err := HashPassword(pw)
	if err != nil {
		t.Fatalf("HashPassword 1 failed: %v", err)
	}
	h2, err := HashPassword(pw)
	if err != nil {
		t.Fatalf("HashPassword 2 failed: %v", err)
	}
	if h1 == h2 || !strings.HasPrefix(h1, "$argon2id$") {
		t.Fatalf("expected unique salted argon2id hashes")
	}

	ok, err := VerifyPassword(pw, h1)
	if err != nil || !ok {
		t.Fatalf("expected valid password to verify: ok=%v err=%v", ok, err)
	}
	ok, err = VerifyPassword("wrong-password-12345", h1)
	if err != nil || ok {
		t.Fatalf("expected wrong password to fail verification")
	}
	if _, err := HashPassword("short"); err != ErrWeakPassword {
		t.Fatalf("expected ErrWeakPassword, got %v", err)
	}
}
