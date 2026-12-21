package adminauth

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"fmt"
	"strings"

	"golang.org/x/crypto/argon2"
)

// OWASP-aligned Argon2id parameters for administrator password hashing.
const (
	argonMemoryKB   = 64 * 1024 // 64 MiB
	argonIterations = 3
	argonParallel   = 2
	argonSaltBytes  = 16
	argonKeyBytes   = 32
	MinPasswordLen  = 12
	MaxPasswordLen  = 128
)

var (
	ErrWeakPassword  = errors.New("password must be between 12 and 128 bytes")
	ErrInvalidCreds  = errors.New("invalid administrator credentials")
	ErrMalformedHash = errors.New("malformed argon2id hash")
)

// HashPassword hashes an administrator password with Argon2id and a unique CSPRNG salt.
func HashPassword(password string) (string, error) {
	if len(password) < MinPasswordLen || len(password) > MaxPasswordLen {
		return "", ErrWeakPassword
	}
	salt := make([]byte, argonSaltBytes)
	if _, err := rand.Read(salt); err != nil {
		return "", err
	}
	hash := argon2.IDKey([]byte(password), salt, argonIterations, argonMemoryKB, argonParallel, argonKeyBytes)
	return fmt.Sprintf(
		"$argon2id$v=%d$m=%d,t=%d,p=%d$%s$%s",
		argon2.Version,
		argonMemoryKB,
		argonIterations,
		argonParallel,
		base64.RawStdEncoding.EncodeToString(salt),
		base64.RawStdEncoding.EncodeToString(hash),
	), nil
}

// VerifyPassword performs constant-time Argon2id verification.
func VerifyPassword(password, encoded string) (bool, error) {
	if len(password) == 0 || len(password) > MaxPasswordLen {
		return false, nil
	}
	parts := strings.Split(encoded, "$")
	if len(parts) != 6 || parts[1] != "argon2id" {
		return false, ErrMalformedHash
	}
	var version int
	if _, err := fmt.Sscanf(parts[2], "v=%d", &version); err != nil || version != argon2.Version {
		return false, ErrMalformedHash
	}
	var mem uint32
	var iter uint32
	var par uint8
	if _, err := fmt.Sscanf(parts[3], "m=%d,t=%d,p=%d", &mem, &iter, &par); err != nil || mem == 0 || mem > 256*1024 || iter == 0 || iter > 10 || par == 0 || par > 8 {
		return false, ErrMalformedHash
	}
	salt, err := base64.RawStdEncoding.DecodeString(parts[4])
	if err != nil || len(salt) < 8 {
		return false, ErrMalformedHash
	}
	expected, err := base64.RawStdEncoding.DecodeString(parts[5])
	if err != nil || len(expected) < 16 {
		return false, ErrMalformedHash
	}
	actual := argon2.IDKey([]byte(password), salt, iter, mem, par, uint32(len(expected)))
	return subtle.ConstantTimeCompare(actual, expected) == 1, nil
}
