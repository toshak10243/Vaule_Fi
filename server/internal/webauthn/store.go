package webauthn

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	db "valufi/server/db/generated"
)

// PostgresStore persists WebAuthn ceremony challenges, single-use enrollment authorizations,
// and public passkey credentials using transactional row locking.
type PostgresStore struct {
	pool *pgxpool.Pool
	q    *db.Queries
}

func NewPostgresStore(pool *pgxpool.Pool) *PostgresStore {
	return &PostgresStore{pool: pool, q: db.New(pool)}
}

func toUUID(s string) (pgtype.UUID, error) {
	var id pgtype.UUID
	if err := id.Scan(s); err != nil {
		return pgtype.UUID{}, err
	}
	return id, nil
}

func (s *PostgresStore) SaveChallenge(ctx context.Context, userID *string, ceremony, challengeB64 string, session any, expiresAt time.Time) error {
	raw, err := json.Marshal(session)
	if err != nil {
		return err
	}
	var uid pgtype.UUID
	if userID != nil && *userID != "" {
		uid, err = toUUID(*userID)
		if err != nil {
			return err
		}
	}
	_, err = s.q.CreateWebAuthnChallenge(ctx, db.CreateWebAuthnChallengeParams{
		UserID:       uid,
		Ceremony:     ceremony,
		ChallengeB64: challengeB64,
		SessionJson:  raw,
		ExpiresAt:    expiresAt.UTC(),
	})
	return err
}

// ConsumeChallengeTx atomically locks and consumes a single-use ceremony challenge.
func (s *PostgresStore) ConsumeChallengeTx(ctx context.Context, ceremony, challengeB64 string, now time.Time) ([]byte, pgtype.UUID, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, pgtype.UUID{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	qtx := s.q.WithTx(tx)
	row, err := qtx.GetWebAuthnChallengeForUpdate(ctx, db.GetWebAuthnChallengeForUpdateParams{
		ChallengeB64: challengeB64,
		Ceremony:     ceremony,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, pgtype.UUID{}, ErrInvalidChallenge
		}
		return nil, pgtype.UUID{}, err
	}
	if row.ConsumedAt.Valid || !row.ExpiresAt.After(now.UTC()) {
		return nil, pgtype.UUID{}, ErrInvalidChallenge
	}
	if _, err := qtx.ConsumeWebAuthnChallenge(ctx, db.ConsumeWebAuthnChallengeParams{
		ID:         row.ID,
		ConsumedAt: pgtype.Timestamptz{Time: now.UTC(), Valid: true},
	}); err != nil {
		return nil, pgtype.UUID{}, ErrInvalidChallenge
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, pgtype.UUID{}, err
	}
	return row.SessionJson, row.UserID, nil
}

// SaveEnrollmentAuth persists a SHA-256 digest of a single-use, purpose-bound enrollment token.
func (s *PostgresStore) SaveEnrollmentAuth(ctx context.Context, userID, purpose, tokenDigest string, expiresAt time.Time) error {
	uid, err := toUUID(userID)
	if err != nil {
		return err
	}
	_, err = s.q.CreateEnrollmentAuthorization(ctx, db.CreateEnrollmentAuthorizationParams{
		UserID:      uid,
		Purpose:     purpose,
		TokenDigest: tokenDigest,
		ExpiresAt:   expiresAt.UTC(),
	})
	return err
}

// ConsumeEnrollmentAuthTx atomically locks and consumes a single-use, purpose-bound enrollment token.
func (s *PostgresStore) ConsumeEnrollmentAuthTx(ctx context.Context, rawToken, purpose string, now time.Time) (string, error) {
	digest := HashEnrollmentToken(rawToken)
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return "", err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	qtx := s.q.WithTx(tx)
	row, err := qtx.GetEnrollmentAuthorizationForUpdate(ctx, db.GetEnrollmentAuthorizationForUpdateParams{
		TokenDigest: digest,
		Purpose:     purpose,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return "", ErrInvalidAuth
		}
		return "", err
	}
	if row.ConsumedAt.Valid || row.RevokedAt.Valid || !row.ExpiresAt.After(now.UTC()) {
		return "", ErrInvalidAuth
	}
	if _, err := qtx.ConsumeEnrollmentAuthorization(ctx, db.ConsumeEnrollmentAuthorizationParams{
		ID:         row.ID,
		ConsumedAt: pgtype.Timestamptz{Time: now.UTC(), Valid: true},
	}); err != nil {
		return "", ErrInvalidAuth
	}
	if err := tx.Commit(ctx); err != nil {
		return "", err
	}
	return row.UserID.String(), nil
}

func (s *PostgresStore) SaveCredential(ctx context.Context, id, userID, credID string, publicKey []byte, signCount int64, transports []string) error {
	cid, err := toUUID(id)
	if err != nil {
		return err
	}
	uid, err := toUUID(userID)
	if err != nil {
		return err
	}
	_, err = s.q.CreatePasskeyCredential(ctx, db.CreatePasskeyCredentialParams{
		ID:           cid,
		UserID:       uid,
		CredentialID: credID,
		PublicKey:    publicKey,
		SignCount:    signCount,
		Transports:   transports,
	})
	return err
}

func (s *PostgresStore) GetActiveCredentialByID(ctx context.Context, credID string) (db.PasskeyCredential, error) {
	return s.q.GetPasskeyCredentialByID(ctx, credID)
}

func (s *PostgresStore) UpdateSignCount(ctx context.Context, id string, signCount int64, now time.Time) error {
	cid, err := toUUID(id)
	if err != nil {
		return err
	}
	_, err = s.q.UpdatePasskeySignCount(ctx, db.UpdatePasskeySignCountParams{
		ID:         cid,
		SignCount:  signCount,
		LastUsedAt: pgtype.Timestamptz{Time: now.UTC(), Valid: true},
	})
	return err
}

func (s *PostgresStore) ListActiveCredentials(ctx context.Context, userID string) ([]db.PasskeyCredential, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return nil, err
	}
	return s.q.ListActivePasskeyCredentialsByUser(ctx, uid)
}

func (s *PostgresStore) RevokeCredential(ctx context.Context, credID, userID string, now time.Time) error {
	cid, err := toUUID(credID)
	if err != nil {
		return ErrCredentialRevoke
	}
	uid, err := toUUID(userID)
	if err != nil {
		return ErrCredentialRevoke
	}
	if _, err := s.q.RevokePasskeyCredential(ctx, db.RevokePasskeyCredentialParams{
		ID:        cid,
		UserID:    uid,
		RevokedAt: pgtype.Timestamptz{Time: now.UTC(), Valid: true},
	}); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrCredentialRevoke
		}
		return err
	}
	return nil
}
