package profiles

import (
	"strings"
	"testing"
)

func TestValidateDisplayName(t *testing.T) {
	got, err := ValidateDisplayName("  Toshak Sharma  ")
	if err != nil || got != "Toshak Sharma" {
		t.Fatalf("expected trimmed name, got %q, err=%v", got, err)
	}
	if _, err := ValidateDisplayName(strings.Repeat("a", MaxDisplayName+1)); err == nil {
		t.Fatalf("expected error for oversized display name")
	}
}

func TestValidatePreferences(t *testing.T) {
	lang, cur, tz, err := ValidatePreferences("en-IN", "inr", "UTC")
	if err != nil {
		t.Fatalf("expected valid preferences, got %v", err)
	}
	if lang != "en-IN" || cur != "INR" || tz != "UTC" {
		t.Fatalf("unexpected normalized values: %s %s %s", lang, cur, tz)
	}
	if _, _, _, err := ValidatePreferences("xx", "INR", "UTC"); err != ErrInvalidLanguage {
		t.Fatalf("expected ErrInvalidLanguage, got %v", err)
	}
	if _, _, _, err := ValidatePreferences("en", "ZZZ", "UTC"); err != ErrInvalidCurrency {
		t.Fatalf("expected ErrInvalidCurrency, got %v", err)
	}
	if _, _, _, err := ValidatePreferences("en", "INR", "Invalid/Zone"); err != ErrInvalidTimezone {
		t.Fatalf("expected ErrInvalidTimezone, got %v", err)
	}
}

func TestReferralCodeGenerationAndNormalization(t *testing.T) {
	seen := make(map[string]bool)
	for i := 0; i < 50; i++ {
		code, err := GenerateReferralCode(8)
		if err != nil {
			t.Fatalf("GenerateReferralCode failed: %v", err)
		}
		if len(code) != 8 {
			t.Fatalf("expected length 8, got %d", len(code))
		}
		norm, err := NormalizeReferralCode(" " + strings.ToLower(code) + " ")
		if err != nil || norm != code {
			t.Fatalf("NormalizeReferralCode failed for %q: %v", code, err)
		}
		if seen[code] {
			t.Fatalf("unexpected duplicate code in 50 draws: %s", code)
		}
		seen[code] = true
	}
	if _, err := NormalizeReferralCode("O0I1ABCD"); err != ErrInvalidReferral {
		t.Fatalf("expected ambiguous chars 0/1/I/O to be rejected, got %v", err)
	}
}
