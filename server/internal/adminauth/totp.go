package adminauth

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"io"
	"time"

	"github.com/pquerna/otp"
	"github.com/pquerna/otp/totp"
)

const (
	TOTPKeyBytes = 32 // AES-256
	TOTPIssuer   = "ValuFi Admin"
)

var (
	ErrInvalidTOTPKey  = errors.New("totp encryption key must be 32 bytes")
	ErrInvalidTOTPCode = errors.New("invalid totp code")
	ErrDecryptFailed   = errors.New("could not decrypt totp secret")
)

// GenerateTOTPSecret creates a CSPRNG TOTP secret and otpauth enrollment URI for an admin account.
// The raw secret must be encrypted with EncryptTOTPSecret before persistence and never logged.
func GenerateTOTPSecret(accountEmail string) (secret, otpauthURI string, err error) {
	key, err := totp.Generate(totp.GenerateOpts{
		Issuer:      TOTPIssuer,
		AccountName: accountEmail,
		Period:      30,
		Digits:      otp.DigitsSix,
		Algorithm:   otp.AlgorithmSHA1,
	})
	if err != nil {
		return "", "", err
	}
	return key.Secret(), key.URL(), nil
}

// ValidateTOTPCode verifies a 6-digit TOTP code with strict 30-second window and +/-1 skew.
func ValidateTOTPCode(code, secret string, now time.Time) bool {
	valid, err := totp.ValidateCustom(code, secret, now.UTC(), totp.ValidateOpts{
		Period:    30,
		Skew:      1,
		Digits:    otp.DigitsSix,
		Algorithm: otp.AlgorithmSHA1,
	})
	return err == nil && valid
}

// EncryptTOTPSecret encrypts a TOTP secret using AES-256-GCM with a random 12-byte nonce.
func EncryptTOTPSecret(key []byte, plaintext string) (string, error) {
	if len(key) != TOTPKeyBytes {
		return "", ErrInvalidTOTPKey
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return "", err
	}
	ciphertext := gcm.Seal(nonce, nonce, []byte(plaintext), nil)
	return base64.RawURLEncoding.EncodeToString(ciphertext), nil
}

// DecryptTOTPSecret decrypts an AES-256-GCM encrypted TOTP secret.
func DecryptTOTPSecret(key []byte, encoded string) (string, error) {
	if len(key) != TOTPKeyBytes {
		return "", ErrInvalidTOTPKey
	}
	raw, err := base64.RawURLEncoding.DecodeString(encoded)
	if err != nil {
		return "", ErrDecryptFailed
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return "", ErrDecryptFailed
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", ErrDecryptFailed
	}
	nonceSize := gcm.NonceSize()
	if len(raw) < nonceSize {
		return "", ErrDecryptFailed
	}
	plaintext, err := gcm.Open(nil, raw[:nonceSize], raw[nonceSize:], nil)
	if err != nil {
		return "", ErrDecryptFailed
	}
	return string(plaintext), nil
}
