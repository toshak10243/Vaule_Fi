package otp

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"strings"
)

const (
	DefaultLength = 6
	MinLength     = 6
	MaxLength     = 10
	MinSecretLen  = 32

	PurposeSignupEmailVerification = "signup_email_verification"
)

var (
	ErrInvalidLength = errors.New("otp length must be between 6 and 10 digits")
	ErrWeakSecret    = errors.New("otp hmac secret must be at least 32 bytes")
)

// Generator creates unbiased numeric OTPs using crypto/rand and computes
// domain-separated keyed HMAC-SHA256 digests so plaintext OTPs are never stored.
type Generator struct {
	secret []byte
	length int
}

// NewGenerator validates the independent server secret and OTP length.
func NewGenerator(secret []byte, length int) (*Generator, error) {
	if len(secret) < MinSecretLen {
		return nil, ErrWeakSecret
	}
	if length < MinLength || length > MaxLength {
		return nil, ErrInvalidLength
	}
	copied := make([]byte, len(secret))
	copy(copied, secret)
	return &Generator{secret: copied, length: length}, nil
}

// Generate returns a cryptographically random, zero-padded numeric OTP string
// sampled uniformly from [0, 10^length) using math/big + crypto/rand (no modulo bias).
func (g *Generator) Generate() (string, error) {
	upper := new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(g.length)), nil)
	n, err := rand.Int(rand.Reader, upper)
	if err != nil {
		return "", fmt.Errorf("generate otp: %w", err)
	}
	return fmt.Sprintf("%0*s", g.length, n.String()), nil
}

// Digest computes a hex-encoded HMAC-SHA256 bound to challengeID, purpose,
// recipientEmailNormalized, and otp.
func (g *Generator) Digest(challengeID, purpose, recipientEmailNormalized, code string) string {
	mac := hmac.New(sha256.New, g.secret)
	mac.Write([]byte("valufi-otp-v1"))
	mac.Write([]byte{0})
	mac.Write([]byte(strings.TrimSpace(challengeID)))
	mac.Write([]byte{0})
	mac.Write([]byte(strings.TrimSpace(purpose)))
	mac.Write([]byte{0})
	mac.Write([]byte(strings.ToLower(strings.TrimSpace(recipientEmailNormalized))))
	mac.Write([]byte{0})
	mac.Write([]byte(strings.TrimSpace(code)))
	return hex.EncodeToString(mac.Sum(nil))
}

// Verify compares the expected hex digest against the computed HMAC using
// constant-time hmac.Equal.
func (g *Generator) Verify(expectedDigestHex, challengeID, purpose, recipientEmailNormalized, code string) bool {
	if len(expectedDigestHex) != 64 {
		return false
	}
	expectedBytes, err := hex.DecodeString(expectedDigestHex)
	if err != nil {
		return false
	}
	computedHex := g.Digest(challengeID, purpose, recipientEmailNormalized, code)
	computedBytes, err := hex.DecodeString(computedHex)
	if err != nil {
		return false
	}
	return hmac.Equal(expectedBytes, computedBytes)
}

// IsValidFormat checks that code is strictly ASCII digits of the configured length.
func (g *Generator) IsValidFormat(code string) bool {
	if len(code) != g.length {
		return false
	}
	for i := 0; i < len(code); i++ {
		if code[i] < '0' || code[i] > '9' {
			return false
		}
	}
	return true
}
