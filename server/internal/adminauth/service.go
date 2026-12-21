package adminauth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	db "valufi/server/db/generated"
	"valufi/server/internal/httpx"
)

const (
	AdminTokenBytes   = 32
	DefaultSessionTTL = 8 * time.Hour
)

// Service provides isolated administrator session management, MFA gating, and audit logging.
// It never shares credentials, tokens, or tables with consumer authentication.
type Service struct {
	pool       *pgxpool.Pool
	q          *db.Queries
	sessionTTL time.Duration
	clock      func() time.Time
}

func NewService(pool *pgxpool.Pool, sessionTTL time.Duration, clock func() time.Time) *Service {
	if sessionTTL <= 0 {
		sessionTTL = DefaultSessionTTL
	}
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	return &Service{
		pool:       pool,
		q:          db.New(pool),
		sessionTTL: sessionTTL,
		clock:      clock,
	}
}

func HashAdminToken(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func GenerateAdminToken() (raw, digest string, err error) {
	var b [AdminTokenBytes]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", "", err
	}
	raw = base64.RawURLEncoding.EncodeToString(b[:])
	return raw, HashAdminToken(raw), nil
}

// createVerifiedSession is unexported so no external caller can mint an admin session
// by supplying an arbitrary non-zero mfaVerifiedAt timestamp.
func (s *Service) createVerifiedSession(ctx context.Context, adminUserID string, mfaVerifiedAt time.Time) (string, error) {
	if mfaVerifiedAt.IsZero() {
		return "", ErrForbidden
	}
	var uid pgtype.UUID
	if err := uid.Scan(adminUserID); err != nil {
		return "", ErrUnauthorized
	}
	raw, digest, err := GenerateAdminToken()
	if err != nil {
		return "", err
	}
	now := s.clock().UTC()
	if _, err := s.q.CreateAdminSession(ctx, db.CreateAdminSessionParams{
		AdminUserID:   uid,
		TokenDigest:   digest,
		MfaVerifiedAt: mfaVerifiedAt.UTC(),
		ExpiresAt:     now.Add(s.sessionTTL),
	}); err != nil {
		return "", err
	}
	return raw, nil
}

// ValidateSession verifies an opaque admin bearer token against PostgreSQL.
func (s *Service) ValidateSession(ctx context.Context, rawToken string) (Principal, error) {
	if strings.TrimSpace(rawToken) == "" {
		return Principal{}, ErrUnauthorized
	}
	row, err := s.q.GetActiveAdminSessionByDigest(ctx, db.GetActiveAdminSessionByDigestParams{
		TokenDigest: HashAdminToken(rawToken),
		ExpiresAt:   s.clock().UTC(),
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Principal{}, ErrUnauthorized
		}
		return Principal{}, err
	}
	return Principal{
		AdminUserID: row.AdminUserID.String(),
		SessionID:   row.ID.String(),
		Role:        row.Role,
		MFAVerified: !row.MfaVerifiedAt.IsZero(),
	}, nil
}

func (s *Service) RevokeSession(ctx context.Context, sessionID string) error {
	var sid pgtype.UUID
	if err := sid.Scan(sessionID); err != nil {
		return ErrUnauthorized
	}
	return s.q.RevokeAdminSession(ctx, db.RevokeAdminSessionParams{
		ID:        sid,
		RevokedAt: pgtype.Timestamptz{Time: s.clock().UTC(), Valid: true},
	})
}

func (s *Service) RecordAudit(ctx context.Context, adminUserID, action, outcome, requestID string) error {
	var uid pgtype.UUID
	if adminUserID != "" {
		_ = uid.Scan(adminUserID)
	}
	return s.q.InsertAdminAuditEvent(ctx, db.InsertAdminAuditEventParams{
		AdminUserID: uid,
		Action:      action,
		Outcome:     outcome,
		RequestID:   requestID,
	})
}

// RequireSession validates an admin bearer token server-side and rejects consumer tokens.
func (s *Service) RequireSession() gin.HandlerFunc {
	return func(c *gin.Context) {
		hdr := c.GetHeader("Authorization")
		if !strings.HasPrefix(hdr, "Bearer ") {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
			c.Abort()
			return
		}
		token := strings.TrimSpace(strings.TrimPrefix(hdr, "Bearer "))
		p, err := s.ValidateSession(c.Request.Context(), token)
		if err != nil {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired admin session.")
			c.Abort()
			return
		}
		c.Set(adminPrincipalKey, p)
		c.Next()
	}
}
