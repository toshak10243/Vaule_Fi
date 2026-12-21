package sessions

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"strings"
	"time"
)

const (
	RefreshTokenBytes   = 32
	MinSigningKeyLen    = 32
	MaxAccessTokenBytes = 4096
	MaxClockSkew        = 30 * time.Second
	DefaultIssuer       = "valufi-api"
	DefaultAudience     = "valufi-mobile"
)

var (
	ErrInvalidToken = errors.New("invalid or expired token")
	ErrWeakKey      = errors.New("jwt signing secret must be at least 32 bytes")
)

// AccessClaims carries minimal non-PII identity scope inside short-lived access JWTs.
type AccessClaims struct {
	Issuer    string `json:"iss"`
	Audience  string `json:"aud"`
	Subject   string `json:"sub"` // user_id
	SessionID string `json:"sid"`
	DeviceID  string `json:"did"`
	IssuedAt  int64  `json:"iat"`
	ExpiresAt int64  `json:"exp"`
}

// TokenManager issues and verifies HS256 access JWTs and CSPRNG opaque refresh tokens
// using the Go standard library only (zero external JWT dependencies).
type TokenManager struct {
	secret    []byte
	issuer    string
	audience  string
	accessTTL time.Duration
	clock     func() time.Time
}

func NewTokenManager(secret []byte, issuer, audience string, accessTTL time.Duration, clock func() time.Time) (*TokenManager, error) {
	if len(secret) < MinSigningKeyLen {
		return nil, ErrWeakKey
	}
	if issuer == "" {
		issuer = DefaultIssuer
	}
	if audience == "" {
		audience = DefaultAudience
	}
	if accessTTL <= 0 {
		accessTTL = 15 * time.Minute
	}
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	copied := make([]byte, len(secret))
	copy(copied, secret)
	return &TokenManager{
		secret:    copied,
		issuer:    issuer,
		audience:  audience,
		accessTTL: accessTTL,
		clock:     clock,
	}, nil
}

// IssueAccessToken signs a short-lived HS256 JWT containing only user/session/device IDs.
func (m *TokenManager) IssueAccessToken(userID, sessionID, deviceID string) (string, time.Time, error) {
	now := m.clock().UTC()
	exp := now.Add(m.accessTTL)

	headerJSON, err := json.Marshal(struct {
		Alg string `json:"alg"`
		Typ string `json:"typ"`
	}{Alg: "HS256", Typ: "JWT"})
	if err != nil {
		return "", time.Time{}, err
	}

	claimsJSON, err := json.Marshal(AccessClaims{
		Issuer:    m.issuer,
		Audience:  m.audience,
		Subject:   userID,
		SessionID: sessionID,
		DeviceID:  deviceID,
		IssuedAt:  now.Unix(),
		ExpiresAt: exp.Unix(),
	})
	if err != nil {
		return "", time.Time{}, err
	}

	headerB64 := base64.RawURLEncoding.EncodeToString(headerJSON)
	claimsB64 := base64.RawURLEncoding.EncodeToString(claimsJSON)
	signingInput := headerB64 + "." + claimsB64
	sigB64 := base64.RawURLEncoding.EncodeToString(m.sign(signingInput))

	return signingInput + "." + sigB64, exp, nil
}

// VerifyAccessToken strictly validates token size, HS256 algorithm, typ, signature, issuer, audience, iat, and exp.
func (m *TokenManager) VerifyAccessToken(raw string) (AccessClaims, error) {
	if len(raw) == 0 || len(raw) > MaxAccessTokenBytes {
		return AccessClaims{}, ErrInvalidToken
	}
	parts := strings.Split(raw, ".")
	if len(parts) != 3 {
		return AccessClaims{}, ErrInvalidToken
	}

	headerBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return AccessClaims{}, ErrInvalidToken
	}
	var hdr struct {
		Alg string `json:"alg"`
		Typ string `json:"typ"`
	}
	if err := json.Unmarshal(headerBytes, &hdr); err != nil || hdr.Alg != "HS256" || hdr.Typ != "JWT" {
		return AccessClaims{}, ErrInvalidToken
	}

	signingInput := parts[0] + "." + parts[1]
	sigBytes, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return AccessClaims{}, ErrInvalidToken
	}
	if !hmac.Equal(sigBytes, m.sign(signingInput)) {
		return AccessClaims{}, ErrInvalidToken
	}

	claimsBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return AccessClaims{}, ErrInvalidToken
	}
	var claims AccessClaims
	if err := json.Unmarshal(claimsBytes, &claims); err != nil {
		return AccessClaims{}, ErrInvalidToken
	}

	nowUnix := m.clock().UTC().Unix()
	skew := int64(MaxClockSkew.Seconds())
	if claims.Issuer != m.issuer || claims.Audience != m.audience {
		return AccessClaims{}, ErrInvalidToken
	}
	if claims.Subject == "" || claims.SessionID == "" || claims.DeviceID == "" {
		return AccessClaims{}, ErrInvalidToken
	}
	if claims.IssuedAt <= 0 || claims.IssuedAt > nowUnix+skew {
		return AccessClaims{}, ErrInvalidToken
	}
	if claims.ExpiresAt <= nowUnix || claims.ExpiresAt <= claims.IssuedAt {
		return AccessClaims{}, ErrInvalidToken
	}
	return claims, nil
}

func (m *TokenManager) sign(input string) []byte {
	mac := hmac.New(sha256.New, m.secret)
	mac.Write([]byte(input))
	return mac.Sum(nil)
}

// GenerateOpaqueRefreshToken returns a CSPRNG 32-byte URL-safe opaque token and its SHA-256 hex digest.
// Only the digest is ever persisted in PostgreSQL.
func GenerateOpaqueRefreshToken() (rawToken, digestHex string, err error) {
	var b [RefreshTokenBytes]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", "", err
	}
	rawToken = base64.RawURLEncoding.EncodeToString(b[:])
	return rawToken, HashRefreshToken(rawToken), nil
}

// HashRefreshToken returns the SHA-256 hex digest of an opaque refresh token.
func HashRefreshToken(rawToken string) string {
	sum := sha256.Sum256([]byte(rawToken))
	return hex.EncodeToString(sum[:])
}
