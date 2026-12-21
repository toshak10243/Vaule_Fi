package profiles

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	db "valufi/server/db/generated"
)

type Repository interface {
	UpsertProfile(ctx context.Context, userID, displayName string, now time.Time) (Profile, error)
	GetProfile(ctx context.Context, userID string) (Profile, error)
	UpsertPreferences(ctx context.Context, userID, lang, currency, tz string, now time.Time) (Preferences, error)
	GetPreferences(ctx context.Context, userID string) (Preferences, error)
	GetReferralCodeByUser(ctx context.Context, userID string) (string, error)
	CreateReferralCode(ctx context.Context, userID, code string) (string, error)
	CountReferrals(ctx context.Context, referrerUserID string) (int64, error)
	AttributeReferralTx(ctx context.Context, referredUserID, normalizedCode string, now time.Time) error
}

type PostgresRepository struct {
	pool *pgxpool.Pool
	q    *db.Queries
}

func NewPostgresRepository(pool *pgxpool.Pool) *PostgresRepository {
	return &PostgresRepository{pool: pool, q: db.New(pool)}
}

func toUUID(s string) (pgtype.UUID, error) {
	var id pgtype.UUID
	if err := id.Scan(s); err != nil {
		return pgtype.UUID{}, ErrNotFound
	}
	return id, nil
}

func (r *PostgresRepository) UpsertProfile(ctx context.Context, userID, displayName string, now time.Time) (Profile, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return Profile{}, err
	}
	row, err := r.q.UpsertUserProfile(ctx, db.UpsertUserProfileParams{
		UserID:      uid,
		DisplayName: displayName,
		UpdatedAt:   now.UTC(),
	})
	if err != nil {
		return Profile{}, err
	}
	return Profile{
		UserID:      row.UserID.String(),
		DisplayName: row.DisplayName,
		CreatedAt:   row.CreatedAt.UTC(),
		UpdatedAt:   row.UpdatedAt.UTC(),
	}, nil
}

func (r *PostgresRepository) GetProfile(ctx context.Context, userID string) (Profile, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return Profile{}, err
	}
	row, err := r.q.GetUserProfile(ctx, uid)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Profile{}, ErrNotFound
		}
		return Profile{}, err
	}
	return Profile{
		UserID:      row.UserID.String(),
		DisplayName: row.DisplayName,
		CreatedAt:   row.CreatedAt.UTC(),
		UpdatedAt:   row.UpdatedAt.UTC(),
	}, nil
}

func (r *PostgresRepository) UpsertPreferences(ctx context.Context, userID, lang, currency, tz string, now time.Time) (Preferences, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return Preferences{}, err
	}
	row, err := r.q.UpsertUserPreferences(ctx, db.UpsertUserPreferencesParams{
		UserID:            uid,
		PreferredLanguage: lang,
		PreferredCurrency: currency,
		Timezone:          tz,
		UpdatedAt:         now.UTC(),
	})
	if err != nil {
		return Preferences{}, err
	}
	return Preferences{
		UserID:            row.UserID.String(),
		PreferredLanguage: row.PreferredLanguage,
		PreferredCurrency: row.PreferredCurrency,
		Timezone:          row.Timezone,
		CreatedAt:         row.CreatedAt.UTC(),
		UpdatedAt:         row.UpdatedAt.UTC(),
	}, nil
}

func (r *PostgresRepository) GetPreferences(ctx context.Context, userID string) (Preferences, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return Preferences{}, err
	}
	row, err := r.q.GetUserPreferences(ctx, uid)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Preferences{}, ErrNotFound
		}
		return Preferences{}, err
	}
	return Preferences{
		UserID:            row.UserID.String(),
		PreferredLanguage: row.PreferredLanguage,
		PreferredCurrency: row.PreferredCurrency,
		Timezone:          row.Timezone,
		CreatedAt:         row.CreatedAt.UTC(),
		UpdatedAt:         row.UpdatedAt.UTC(),
	}, nil
}

func (r *PostgresRepository) GetReferralCodeByUser(ctx context.Context, userID string) (string, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return "", err
	}
	row, err := r.q.GetReferralCodeByUser(ctx, uid)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return "", ErrNotFound
		}
		return "", err
	}
	return row.Code, nil
}

func (r *PostgresRepository) CreateReferralCode(ctx context.Context, userID, code string) (string, error) {
	uid, err := toUUID(userID)
	if err != nil {
		return "", err
	}
	row, err := r.q.CreateReferralCode(ctx, db.CreateReferralCodeParams{
		UserID: uid,
		Code:   code,
	})
	if err != nil {
		return "", err
	}
	return row.Code, nil
}

func (r *PostgresRepository) CountReferrals(ctx context.Context, referrerUserID string) (int64, error) {
	uid, err := toUUID(referrerUserID)
	if err != nil {
		return 0, err
	}
	return r.q.CountReferralsByReferrer(ctx, uid)
}

func (r *PostgresRepository) AttributeReferralTx(ctx context.Context, referredUserID, normalizedCode string, now time.Time) error {
	uid, err := toUUID(referredUserID)
	if err != nil {
		return err
	}

	tx, err := r.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	qtx := r.q.WithTx(tx)

	refCode, err := qtx.GetActiveReferralCode(ctx, normalizedCode)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrInvalidReferral
		}
		return err
	}
	if refCode.UserID == uid {
		return ErrSelfReferral
	}

	if _, err := qtx.GetReferralAttributionByReferredUser(ctx, uid); err == nil {
		return ErrAlreadyReferred
	} else if !errors.Is(err, pgx.ErrNoRows) {
		return err
	}

	if _, err := qtx.CreateReferralAttribution(ctx, db.CreateReferralAttributionParams{
		ReferrerUserID: refCode.UserID,
		ReferredUserID: uid,
		ReferralCodeID: refCode.ID,
		AttributedAt:   now.UTC(),
	}); err != nil {
		return err
	}

	return tx.Commit(ctx)
}
