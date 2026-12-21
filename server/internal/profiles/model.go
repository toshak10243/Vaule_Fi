package profiles

import (
	"crypto/rand"
	"errors"
	"math/big"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	ReferralCodeLength = 8
	// Unambiguous uppercase alphanumeric alphabet (no 0/O/1/I).
	referralAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	MaxDisplayName   = 100
)

var (
	ErrInvalidDisplayName = errors.New("invalid display name")
	ErrInvalidLanguage    = errors.New("unsupported preferred language")
	ErrInvalidCurrency    = errors.New("unsupported preferred currency")
	ErrInvalidTimezone    = errors.New("invalid timezone")
	ErrInvalidReferral    = errors.New("invalid referral code")
	ErrSelfReferral       = errors.New("self-referral is not allowed")
	ErrAlreadyReferred    = errors.New("user already has a referral attribution")
	ErrReferralCollision  = errors.New("could not generate unique referral code")
	ErrNotFound           = errors.New("resource not found")

	supportedLanguages = map[string]bool{
		"en":    true,
		"en-IN": true,
		"hi":    true,
		"hi-IN": true,
	}
	supportedCurrencies = map[string]bool{
		"INR": true,
		"USD": true,
		"EUR": true,
		"GBP": true,
	}
	referralCodeRegex = regexp.MustCompile(`^[A-Z2-9]{8,12}$`)
)

type Profile struct {
	UserID      string    `json:"user_id"`
	DisplayName string    `json:"display_name"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

type Preferences struct {
	UserID            string    `json:"user_id"`
	PreferredLanguage string    `json:"preferred_language"`
	PreferredCurrency string    `json:"preferred_currency"`
	Timezone          string    `json:"timezone"`
	CreatedAt         time.Time `json:"created_at"`
	UpdatedAt         time.Time `json:"updated_at"`
}

type ReferralSummary struct {
	Code          string `json:"code"`
	ReferralCount int64  `json:"referral_count"`
}

func ValidateDisplayName(name string) (string, error) {
	trimmed := strings.TrimSpace(name)
	if utf8.RuneCountInString(trimmed) > MaxDisplayName {
		return "", ErrInvalidDisplayName
	}
	return trimmed, nil
}

func ValidatePreferences(lang, currency, tz string) (string, string, string, error) {
	lang = strings.TrimSpace(lang)
	currency = strings.ToUpper(strings.TrimSpace(currency))
	tz = strings.TrimSpace(tz)

	if !supportedLanguages[lang] {
		return "", "", "", ErrInvalidLanguage
	}
	if !supportedCurrencies[currency] {
		return "", "", "", ErrInvalidCurrency
	}
	if tz == "" || len(tz) > 64 {
		return "", "", "", ErrInvalidTimezone
	}
	if _, err := time.LoadLocation(tz); err != nil {
		return "", "", "", ErrInvalidTimezone
	}
	return lang, currency, tz, nil
}

func NormalizeReferralCode(raw string) (string, error) {
	code := strings.ToUpper(strings.TrimSpace(raw))
	if !referralCodeRegex.MatchString(code) {
		return "", ErrInvalidReferral
	}
	return code, nil
}

// GenerateReferralCode generates a cryptographically random, PII-free referral code.
func GenerateReferralCode(length int) (string, error) {
	if length < 8 || length > 12 {
		length = ReferralCodeLength
	}
	maxIdx := big.NewInt(int64(len(referralAlphabet)))
	var b strings.Builder
	b.Grow(length)
	for i := 0; i < length; i++ {
		n, err := rand.Int(rand.Reader, maxIdx)
		if err != nil {
			return "", err
		}
		b.WriteByte(referralAlphabet[n.Int64()])
	}
	return b.String(), nil
}
