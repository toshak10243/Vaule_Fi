package users

import (
	"crypto/rand"
	"fmt"
	"net/mail"
	"strings"
	"unicode"
	"unicode/utf8"
)

const (
	maxEmailLength = 254
	maxNameRunes   = 120
)

// NormalizeEmail trims whitespace and lowercases the address without applying
// provider-specific dot/plus stripping that could merge distinct accounts.
func NormalizeEmail(raw string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || len(trimmed) > maxEmailLength {
		return "", &FieldValidationError{Fields: map[string]string{"email": "Enter a valid email address."}}
	}
	if strings.ContainsAny(trimmed, "\r\n\t ") {
		return "", &FieldValidationError{Fields: map[string]string{"email": "Enter a valid email address."}}
	}

	parsed, err := mail.ParseAddress(trimmed)
	if err != nil || parsed.Address != trimmed {
		return "", &FieldValidationError{Fields: map[string]string{"email": "Enter a valid email address."}}
	}

	atIdx := strings.LastIndex(parsed.Address, "@")
	if atIdx <= 0 || atIdx == len(parsed.Address)-1 {
		return "", &FieldValidationError{Fields: map[string]string{"email": "Enter a valid email address."}}
	}
	domain := parsed.Address[atIdx+1:]
	if !strings.Contains(domain, ".") || strings.HasPrefix(domain, ".") || strings.HasSuffix(domain, ".") {
		return "", &FieldValidationError{Fields: map[string]string{"email": "Enter a valid email address."}}
	}

	return strings.ToLower(parsed.Address), nil
}

// NormalizeName trims leading/trailing whitespace and rejects empty, overly long,
// or control-character-bearing names.
func NormalizeName(raw string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "", &FieldValidationError{Fields: map[string]string{"name": "Name is required."}}
	}
	if utf8.RuneCountInString(trimmed) > maxNameRunes {
		return "", &FieldValidationError{Fields: map[string]string{"name": "Name is too long."}}
	}
	for _, r := range trimmed {
		if unicode.IsControl(r) {
			return "", &FieldValidationError{Fields: map[string]string{"name": "Name contains invalid characters."}}
		}
	}
	return trimmed, nil
}

// NewUUIDv4 generates a CSPRNG RFC 4122 version-4 UUID string without external dependencies.
func NewUUIDv4() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", fmt.Errorf("generate uuid: %w", err)
	}
	// Set version (4) and RFC 4122 variant (10xx).
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}
