package sessions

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
)

// Device holds non-sensitive metadata for an enrolled user device.
type Device struct {
	ID          string     `json:"id"`
	UserID      string     `json:"-"`
	InstallID   string     `json:"install_id"`
	DeviceLabel string     `json:"device_label"`
	Platform    string     `json:"platform"`
	EnrolledAt  time.Time  `json:"enrolled_at"`
	LastSeenAt  time.Time  `json:"last_seen_at"`
	RevokedAt   *time.Time `json:"revoked_at,omitempty"`
}

// RefreshSession represents a stored opaque refresh token record (digest only).
type RefreshSession struct {
	ID            string     `json:"id"`
	UserID        string     `json:"-"`
	DeviceID      string     `json:"device_id"`
	TokenDigest   string     `json:"-"`
	FamilyID      string     `json:"family_id"`
	ExpiresAt     time.Time  `json:"expires_at"`
	IdleExpiresAt time.Time  `json:"idle_expires_at"`
	RotatedAt     *time.Time `json:"-"`
	RevokedAt     *time.Time `json:"revoked_at,omitempty"`
	ReplacedBy    *string    `json:"-"`
	CreatedAt     time.Time  `json:"created_at"`
}

type Tx interface {
	UpsertDevice(ctx context.Context, id, userID, installID, label, platform string, nowUTC time.Time) (Device, error)
	ListDevices(ctx context.Context, userID string) ([]Device, error)
	RevokeDevice(ctx context.Context, deviceID, userID string, nowUTC time.Time) (Device, error)
	RevokeSessionsByDevice(ctx context.Context, deviceID, userID string, nowUTC time.Time) error
	CreateSession(ctx context.Context, s RefreshSession) (RefreshSession, error)
	GetSessionByDigestForUpdate(ctx context.Context, digestHex string) (RefreshSession, error)
	MarkSessionRotated(ctx context.Context, id, replacedBy string, nowUTC time.Time) error
	RevokeFamily(ctx context.Context, familyID string, nowUTC time.Time) error
	RevokeAllForUser(ctx context.Context, userID string, nowUTC time.Time) error
	RevokeSession(ctx context.Context, sessionID, userID string, nowUTC time.Time) (RefreshSession, error)
	ListActiveSessions(ctx context.Context, userID string, nowUTC time.Time) ([]RefreshSession, error)
	GetUserStatus(ctx context.Context, userID string) (string, error)
	Commit(ctx context.Context) error
	Rollback(ctx context.Context) error
}

type Store interface {
	BeginTx(ctx context.Context) (Tx, error)
}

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
	return &postgresTx{tx: tx, queries: db.New(tx)}, nil
}

type postgresTx struct {
	tx      pgx.Tx
	queries *db.Queries
}

func (t *postgresTx) UpsertDevice(ctx context.Context, id, userID, installID, label, platform string, nowUTC time.Time) (Device, error) {
	pgID, err := parseUUID(id)
	if err != nil {
		return Device{}, ErrInvalidInput
	}
	pgUID, err := parseUUID(userID)
	if err != nil {
		return Device{}, ErrInvalidInput
	}
	row, err := t.queries.UpsertUserDevice(ctx, db.UpsertUserDeviceParams{
		ID:          pgID,
		UserID:      pgUID,
		InstallID:   installID,
		DeviceLabel: label,
		Platform:    platform,
		EnrolledAt:  nowUTC.UTC(),
	})
	if err != nil {
		return Device{}, ErrStore
	}
	return mapDevice(row), nil
}

func (t *postgresTx) ListDevices(ctx context.Context, userID string) ([]Device, error) {
	pgUID, err := parseUUID(userID)
	if err != nil {
		return nil, ErrInvalidInput
	}
	rows, err := t.queries.ListUserDevices(ctx, pgUID)
	if err != nil {
		return nil, ErrStore
	}
	out := make([]Device, 0, len(rows))
	for _, r := range rows {
		out = append(out, mapDevice(r))
	}
	return out, nil
}

func (t *postgresTx) RevokeDevice(ctx context.Context, deviceID, userID string, nowUTC time.Time) (Device, error) {
	pgDID, err := parseUUID(deviceID)
	if err != nil {
		return Device{}, ErrNotFound
	}
	pgUID, err := parseUUID(userID)
	if err != nil {
		return Device{}, ErrInvalidInput
	}
	row, err := t.queries.RevokeUserDevice(ctx, db.RevokeUserDeviceParams{
		ID:        pgDID,
		UserID:    pgUID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Device{}, ErrNotFound
		}
		return Device{}, ErrStore
	}
	return mapDevice(row), nil
}

func (t *postgresTx) RevokeSessionsByDevice(ctx context.Context, deviceID, userID string, nowUTC time.Time) error {
	pgDID, err := parseUUID(deviceID)
	if err != nil {
		return ErrNotFound
	}
	pgUID, err := parseUUID(userID)
	if err != nil {
		return ErrInvalidInput
	}
	if err := t.queries.RevokeSessionsByDevice(ctx, db.RevokeSessionsByDeviceParams{
		DeviceID:  pgDID,
		UserID:    pgUID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) CreateSession(ctx context.Context, s RefreshSession) (RefreshSession, error) {
	pgID, err := parseUUID(s.ID)
	if err != nil {
		return RefreshSession{}, ErrStore
	}
	pgUID, err := parseUUID(s.UserID)
	if err != nil {
		return RefreshSession{}, ErrStore
	}
	pgDID, err := parseUUID(s.DeviceID)
	if err != nil {
		return RefreshSession{}, ErrStore
	}
	pgFID, err := parseUUID(s.FamilyID)
	if err != nil {
		return RefreshSession{}, ErrStore
	}
	row, err := t.queries.CreateRefreshSession(ctx, db.CreateRefreshSessionParams{
		ID:            pgID,
		UserID:        pgUID,
		DeviceID:      pgDID,
		TokenDigest:   s.TokenDigest,
		FamilyID:      pgFID,
		ExpiresAt:     s.ExpiresAt.UTC(),
		IdleExpiresAt: s.IdleExpiresAt.UTC(),
		CreatedAt:     s.CreatedAt.UTC(),
	})
	if err != nil {
		return RefreshSession{}, ErrStore
	}
	return mapSession(row), nil
}

func (t *postgresTx) GetSessionByDigestForUpdate(ctx context.Context, digestHex string) (RefreshSession, error) {
	row, err := t.queries.GetRefreshSessionByDigestForUpdate(ctx, digestHex)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return RefreshSession{}, ErrSessionInvalid
		}
		return RefreshSession{}, ErrStore
	}
	return mapSession(row), nil
}

func (t *postgresTx) MarkSessionRotated(ctx context.Context, id, replacedBy string, nowUTC time.Time) error {
	pgID, err := parseUUID(id)
	if err != nil {
		return ErrStore
	}
	pgRepl, err := parseUUID(replacedBy)
	if err != nil {
		return ErrStore
	}
	if err := t.queries.MarkRefreshSessionRotated(ctx, db.MarkRefreshSessionRotatedParams{
		ID:         pgID,
		RotatedAt:  pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
		ReplacedBy: pgRepl,
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) RevokeFamily(ctx context.Context, familyID string, nowUTC time.Time) error {
	pgFID, err := parseUUID(familyID)
	if err != nil {
		return ErrStore
	}
	if err := t.queries.RevokeRefreshSessionFamily(ctx, db.RevokeRefreshSessionFamilyParams{
		FamilyID:  pgFID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) RevokeAllForUser(ctx context.Context, userID string, nowUTC time.Time) error {
	pgUID, err := parseUUID(userID)
	if err != nil {
		return ErrInvalidInput
	}
	if err := t.queries.RevokeAllUserSessions(ctx, db.RevokeAllUserSessionsParams{
		UserID:    pgUID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	}); err != nil {
		return ErrStore
	}
	return nil
}

func (t *postgresTx) RevokeSession(ctx context.Context, sessionID, userID string, nowUTC time.Time) (RefreshSession, error) {
	pgSID, err := parseUUID(sessionID)
	if err != nil {
		return RefreshSession{}, ErrNotFound
	}
	pgUID, err := parseUUID(userID)
	if err != nil {
		return RefreshSession{}, ErrInvalidInput
	}
	row, err := t.queries.RevokeUserSession(ctx, db.RevokeUserSessionParams{
		ID:        pgSID,
		UserID:    pgUID,
		RevokedAt: pgtype.Timestamptz{Time: nowUTC.UTC(), Valid: true},
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return RefreshSession{}, ErrNotFound
		}
		return RefreshSession{}, ErrStore
	}
	return mapSession(row), nil
}

func (t *postgresTx) ListActiveSessions(ctx context.Context, userID string, nowUTC time.Time) ([]RefreshSession, error) {
	pgUID, err := parseUUID(userID)
	if err != nil {
		return nil, ErrInvalidInput
	}
	rows, err := t.queries.ListActiveUserSessions(ctx, db.ListActiveUserSessionsParams{
		UserID:    pgUID,
		ExpiresAt: nowUTC.UTC(),
	})
	if err != nil {
		return nil, ErrStore
	}
	out := make([]RefreshSession, 0, len(rows))
	for _, r := range rows {
		out = append(out, mapSession(r))
	}
	return out, nil
}

func (t *postgresTx) GetUserStatus(ctx context.Context, userID string) (string, error) {
	pgUID, err := parseUUID(userID)
	if err != nil {
		return "", ErrInvalidInput
	}
	u, err := t.queries.GetUserByID(ctx, pgUID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return "", ErrSessionInvalid
		}
		return "", ErrStore
	}
	return u.Status, nil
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

func mapDevice(r db.UserDevice) Device {
	return Device{
		ID:          formatUUID(r.ID),
		UserID:      formatUUID(r.UserID),
		InstallID:   r.InstallID,
		DeviceLabel: r.DeviceLabel,
		Platform:    r.Platform,
		EnrolledAt:  r.EnrolledAt.UTC(),
		LastSeenAt:  r.LastSeenAt.UTC(),
		RevokedAt:   tsPtr(r.RevokedAt),
	}
}

func mapSession(r db.RefreshSession) RefreshSession {
	var repl *string
	if r.ReplacedBy.Valid {
		s := formatUUID(r.ReplacedBy)
		repl = &s
	}
	return RefreshSession{
		ID:            formatUUID(r.ID),
		UserID:        formatUUID(r.UserID),
		DeviceID:      formatUUID(r.DeviceID),
		TokenDigest:   r.TokenDigest,
		FamilyID:      formatUUID(r.FamilyID),
		ExpiresAt:     r.ExpiresAt.UTC(),
		IdleExpiresAt: r.IdleExpiresAt.UTC(),
		RotatedAt:     tsPtr(r.RotatedAt),
		RevokedAt:     tsPtr(r.RevokedAt),
		ReplacedBy:    repl,
		CreatedAt:     r.CreatedAt.UTC(),
	}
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
