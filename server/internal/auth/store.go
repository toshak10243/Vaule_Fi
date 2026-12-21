package auth

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	db "valufi/server/db/generated"
	"valufi/server/internal/users"
)

// Challenge represents a persisted email verification challenge (never contains plaintext OTP).
type Challenge struct {
	ID                       string
	UserID                   string
	RecipientEmailNormalized string
	Purpose                  string
	CodeDigest               string
	ExpiresAt                time.Time
	Attempts                 int
	MaxAttempts              int
	ResendAfter              time.Time
	ConsumedAt               *time.Time
	RevokedAt                *time.Time
	RequestIP                string
	CreatedAt                time.Time
}

type CreateChallengeParams struct {
	ID                       string
	UserID                   string
	RecipientEmailNormalized string
	Purpose                  string
	CodeDigest               string
	ExpiresAt                time.Time
	MaxAttempts              int
	ResendAfter              time.Time
	RequestIP                string
	CreatedAt                time.Time
}

// Tx provides atomic transactional operations over users and verification challenges.
type Tx interface {
	GetChallengeForUpdate(ctx context.Context, id string) (Challenge, error)
	IncrementAttempts(ctx context.Context, id string) (int, error)
	ConsumeChallenge(ctx context.Context, id string, nowUTC time.Time) (Challenge, error)
	ActivatePendingUser(ctx context.Context, userID string, verifiedAtUTC time.Time) (users.User, error)
	RevokeActiveChallenges(ctx context.Context, userID, purpose string, nowUTC time.Time) error
	RevokeChallengeByID(ctx context.Context, id string, nowUTC time.Time) error
	AcquireRateLimitLock(ctx context.Context, key string) error
	CreateChallenge(ctx context.Context, params CreateChallengeParams) (Challenge, error)
	CountRecentByRecipient(ctx context.Context, emailNormalized, purpose string, sinceUTC time.Time) (int64, error)
	CountRecentByIP(ctx context.Context, ip string, sinceUTC time.Time) (int64, error)
	GetLatestChallengeForUserPurpose(ctx context.Context, userID, purpose string) (Challenge, error)
	GetUserByID(ctx context.Context, userID string) (users.User, error)
	SaveEnrollmentAuthorization(ctx context.Context, userID, purpose, tokenDigest string, expiresAtUTC time.Time) error
	Commit(ctx context.Context) error
	Rollback(ctx context.Context) error
}

// Store abstracts transactional persistence for verification challenges.
type Store interface {
	BeginTx(ctx context.Context) (Tx, error)
}

// PostgresStore implements Store using pgxpool and sqlc-generated queries.
type PostgresStore struct {
	pool *pgxpool.Pool
}

func NewPostgresStore(pool *pgxpool.Pool) *PostgresStore {
	return &PostgresStore{pool: pool}
}

func (s *PostgresStore) BeginTx(ctx context.Context) (Tx, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return nil, ErrStore
	}
	return &postgresTx{
		tx:      tx,
		queries: db.New(tx),
	}, nil
}

type postgresTx struct {
	tx      pgx.Tx
	queries *db.Queries
}

func (t *postgresTx) GetChallengeForUpdate(ctx context.Context, id string) (Challenge, error) {
	pgID, err := parseUUID(id)
	if err != nil {
		return Challenge{}, ErrChallengeInvalid
	}
	row, err := t.queries.GetVerificationChallengeForUpdate(ctx, pgID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Challenge{}, ErrChallengeInvalid
		}
		return Challenge{}, ErrStore
	}
	return mapChallenge(row), nil
}

func (t *postgresTx) IncrementAttempts(ctx context.Context, id string) (int, error) {
	pgID, err := parseUUID(id)
	if err != nil {
		return 0, ErrChallengeInvalid
	}
	n, err := t.queries.IncrementChallengeAttempts(ctx, pgID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return 0, ErrMaxAttemptsExceeded
		}
		return 0, ErrStore
	}
	return int(n), nil
}

func (t *postgresTx) ConsumeChallenge(ctx context.Context, id string, nowUTC time.Time) (Challenge, error) {
	pgID, err := parseUUID(id)
	if err != nil {
		return Challenge{}, ErrChallengeInvalid
	}
	row, err := t.queries.ConsumeVerificationChallenge(ctx, db.ConsumeVerificationChallengeParams{
		ID:         pgID,
		ConsumedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Challenge{}, ErrChallengeInvalid
		}
		return Challenge{}, ErrStore
	}
	return mapChallenge(row), nil
}

func (t *postgresTx) ActivatePendingUser(ctx context.Context, userID string, verifiedAtUTC time.Time) (users.User, error) {
	pgID, err := parseUUID(userID)
	if err != nil {
		return users.User{}, ErrChallengeInvalid
	}
	row, err := t.queries.ActivatePendingUser(ctx, db.ActivatePendingUserParams{
		ID:              pgID,
		EmailVerifiedAt: pgtype.Timestamptz{Time: verifiedAtUTC.UTC(), Valid: true},
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return users.User{}, users.ErrInvalidTransition
		}
		return users.User{}, ErrStore
	}
	return mapUser(row), nil
}

func (t *postgresTx) RevokeActiveChallenges(ctx context.Context, userID, purpose string, nowUTC time.Time) error {
	pgID, err := parseUUID(userID)
	if err != nil {
		return ErrChallengeInvalid
	}
	if err := t.queries.RevokeActiveChallengesForUserPurpose(ctx, db.RevokeActiveChallengesForUserPurposeParams{
		UserID:    pgID,
		Purpose:   purpose,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) RevokeChallengeByID(ctx context.Context, id string, nowUTC time.Time) error {
	pgID, err := parseUUID(id)
	if err != nil {
		return ErrChallengeInvalid
	}
	if err := t.queries.RevokeChallengeByID(ctx, db.RevokeChallengeByIDParams{
		ID:        pgID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) AcquireRateLimitLock(ctx context.Context, key string) error {
	if err := t.queries.AcquireAdvisoryXactLock(ctx, key); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) CreateChallenge(ctx context.Context, params CreateChallengeParams) (Challenge, error) {
	pgID, err := parseUUID(params.ID)
	if err != nil {
		return Challenge{}, ErrStore
	}
	pgUserID, err := parseUUID(params.UserID)
	if err != nil {
		return Challenge{}, ErrStore
	}
	ip := params.RequestIP
	if len(ip) > 64 {
		ip = ip[:64]
	}
	row, err := t.queries.CreateVerificationChallenge(ctx, db.CreateVerificationChallengeParams{
		ID:                       pgID,
		UserID:                   pgUserID,
		RecipientEmailNormalized: params.RecipientEmailNormalized,
		Purpose:                  params.Purpose,
		CodeDigest:               params.CodeDigest,
		ExpiresAt:                params.ExpiresAt.UTC(),
		MaxAttempts:              int32(params.MaxAttempts),
		ResendAfter:              params.ResendAfter.UTC(),
		RequestIp:                ip,
		CreatedAt:                params.CreatedAt.UTC(),
	})
	if err != nil {
		return Challenge{}, ErrStore
	}
	return mapChallenge(row), nil
}

func (t *postgresTx) CountRecentByRecipient(ctx context.Context, emailNormalized, purpose string, sinceUTC time.Time) (int64, error) {
	count, err := t.queries.CountRecentChallengesByRecipient(ctx, db.CountRecentChallengesByRecipientParams{
		RecipientEmailNormalized: emailNormalized,
		Purpose:                  purpose,
		CreatedAt:                sinceUTC.UTC(),
	})
	if err != nil {
		return 0, ErrStore
	}
	return count, nil
}

func (t *postgresTx) CountRecentByIP(ctx context.Context, ip string, sinceUTC time.Time) (int64, error) {
	if strings.TrimSpace(ip) == "" {
		return 0, nil
	}
	count, err := t.queries.CountRecentChallengesByIP(ctx, db.CountRecentChallengesByIPParams{
		RequestIp: ip,
		CreatedAt: sinceUTC.UTC(),
	})
	if err != nil {
		return 0, ErrStore
	}
	return count, nil
}

func (t *postgresTx) GetLatestChallengeForUserPurpose(ctx context.Context, userID, purpose string) (Challenge, error) {
	pgID, err := parseUUID(userID)
	if err != nil {
		return Challenge{}, ErrChallengeInvalid
	}
	row, err := t.queries.GetLatestChallengeForUserPurpose(ctx, db.GetLatestChallengeForUserPurposeParams{
		UserID:  pgID,
		Purpose: purpose,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Challenge{}, users.ErrNotFound
		}
		return Challenge{}, ErrStore
	}
	return mapChallenge(row), nil
}

func (t *postgresTx) GetUserByID(ctx context.Context, userID string) (users.User, error) {
	pgID, err := parseUUID(userID)
	if err != nil {
		return users.User{}, ErrChallengeInvalid
	}
	row, err := t.queries.GetUserByID(ctx, pgID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return users.User{}, users.ErrNotFound
		}
		return users.User{}, ErrStore
	}
	return mapUser(row), nil
}

func (t *postgresTx) Commit(ctx context.Context) error {
	if err := t.tx.Commit(ctx); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) Rollback(ctx context.Context) error {
	return t.tx.Rollback(ctx)
}

func mapChallenge(r db.VerificationChallenge) Challenge {
	return Challenge{
		ID:                       formatUUID(r.ID),
		UserID:                   formatUUID(r.UserID),
		RecipientEmailNormalized: r.RecipientEmailNormalized,
		Purpose:                  r.Purpose,
		CodeDigest:               r.CodeDigest,
		ExpiresAt:                r.ExpiresAt.UTC(),
		Attempts:                 int(r.Attempts),
		MaxAttempts:              int(r.MaxAttempts),
		ResendAfter:              r.ResendAfter.UTC(),
		ConsumedAt:               tsPtr(r.ConsumedAt),
		RevokedAt:                tsPtr(r.RevokedAt),
		RequestIP:                r.RequestIp,
		CreatedAt:                r.CreatedAt.UTC(),
	}
}

func mapUser(u db.User) users.User {
	return users.User{
		ID:              formatUUID(u.ID),
		EmailNormalized: u.EmailNormalized,
		EmailVerifiedAt: tsPtr(u.EmailVerifiedAt),
		Name:            u.Name,
		Status:          users.UserStatus(u.Status),
		LastLoginAt:     tsPtr(u.LastLoginAt),
		DeletedAt:       tsPtr(u.DeletedAt),
		CreatedAt:       u.CreatedAt.UTC(),
		UpdatedAt:       u.UpdatedAt.UTC(),
	}
}

func (p *postgresTx) SaveEnrollmentAuthorization(ctx context.Context, userID, purpose, tokenDigest string, expiresAtUTC time.Time) error {
	uid, err := parseUUID(userID)
	if err != nil {
		return ErrStore
	}
	_, err = p.queries.CreateEnrollmentAuthorization(ctx, db.CreateEnrollmentAuthorizationParams{
		UserID:      uid,
		Purpose:     purpose,
		TokenDigest: tokenDigest,
		ExpiresAt:   expiresAtUTC.UTC(),
	})
	if err != nil {
		return ErrStore
	}
	return nil
}

func tsPtr(ts pgtype.Timestamptz) *time.Time {
	if !ts.Valid {
		return nil
	}
	t := ts.Time.UTC()
	return &t
}

func parseUUID(raw string) (pgtype.UUID, error) {
	clean := strings.ReplaceAll(strings.TrimSpace(raw), "-", "")
	if len(clean) != 32 {
		return pgtype.UUID{}, errors.New("invalid uuid length")
	}
	var b [16]byte
	if _, err := hex.Decode(b[:], []byte(clean)); err != nil {
		return pgtype.UUID{}, errors.New("invalid uuid hex")
	}
	return pgtype.UUID{Bytes: b, Valid: true}, nil
}

func formatUUID(u pgtype.UUID) string {
	b := u.Bytes
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}
