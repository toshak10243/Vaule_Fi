package webauthn

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"strings"
	"time"

	wa "github.com/go-webauthn/webauthn/webauthn"
)

const (
	EnrollmentTokenBytes     = 32
	DefaultChallengeTTL      = 5 * time.Minute
	DefaultEnrollmentAuthTTL = 10 * time.Minute
)

var (
	ErrInvalidConfig    = errors.New("invalid webauthn configuration")
	ErrInvalidChallenge = errors.New("invalid or expired webauthn challenge")
	ErrInvalidAuth      = errors.New("invalid or expired enrollment authorization")
	ErrCredentialRevoke = errors.New("credential not found or already revoked")
)

type Config struct {
	RPDisplayName string
	RPID          string
	RPOrigins     []string
	ChallengeTTL  time.Duration
	EnrollmentTTL time.Duration
}

func (c Config) Validate() error {
	if strings.TrimSpace(c.RPDisplayName) == "" {
		return ErrInvalidConfig
	}
	if strings.TrimSpace(c.RPID) == "" {
		return ErrInvalidConfig
	}
	if len(c.RPOrigins) == 0 {
		return ErrInvalidConfig
	}
	for _, o := range c.RPOrigins {
		if !strings.HasPrefix(o, "https://") && !strings.HasPrefix(o, "http://localhost") && !strings.HasPrefix(o, "http://127.0.0.1") {
			return ErrInvalidConfig
		}
	}
	return nil
}

// NewEngine constructs a standards-compliant go-webauthn engine with strict origin and RP validation.
func NewEngine(cfg Config) (*wa.WebAuthn, error) {
	if err := cfg.Validate(); err != nil {
		return nil, err
	}
	return wa.New(&wa.Config{
		RPDisplayName: cfg.RPDisplayName,
		RPID:          cfg.RPID,
		RPOrigins:     cfg.RPOrigins,
	})
}

// GenerateEnrollmentToken generates a CSPRNG 32-byte single-use enrollment token
// and its SHA-256 hex digest. Only the digest is ever persisted in PostgreSQL.
func GenerateEnrollmentToken() (rawToken, digestHex string, err error) {
	var b [EnrollmentTokenBytes]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", "", err
	}
	rawToken = base64.RawURLEncoding.EncodeToString(b[:])
	return rawToken, HashEnrollmentToken(rawToken), nil
}

// HashEnrollmentToken returns the SHA-256 hex digest of an enrollment token.
func HashEnrollmentToken(rawToken string) string {
	sum := sha256.Sum256([]byte(rawToken))
	return hex.EncodeToString(sum[:])
}
