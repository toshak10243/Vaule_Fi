package users

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	db "valufi/server/db/generated"
)

const pgUniqueViolation = "23505"

// Repository abstracts identity persistence for unit testing and PostgreSQL execution.
type Repository interface {
	CreatePending(ctx context.Context, id, emailNormalized, name string, nowUTC time.Time) (User, error)
	GetByID(ctx context.Context, id string) (User, error)
	GetByEmailNormalized(ctx context.Context, emailNormalized string) (User, error)
	ActivatePending(ctx context.Context, id string, verifiedAtUTC time.Time) (User, error)
}

// PostgresRepository implements Repository using sqlc-generated pgx/v5 queries.
type PostgresRepository struct {
	queries *db.Queries
}

func NewPostgresRepository(conn db.DBTX) *PostgresRepository {
	return &PostgresRepository{queries: db.New(conn)}
}

func (r *PostgresRepository) CreatePending(ctx context.Context, id, emailNormalized, name string, nowUTC time.Time) (User, error) {
	pgID, err := parsePGUUID(id)
	if err != nil {
		return User{}, ErrInvalidInput
	}

	row, err := r.queries.CreatePendingUser(ctx, db.CreatePendingUserParams{
		ID:              pgID,
		EmailNormalized: emailNormalized,
		Name:            name,
		CreatedAt:       nowUTC.UTC(),
	})
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == pgUniqueViolation {
			return User{}, ErrEmailAlreadyExists
		}
		return User{}, ErrRepository
	}
	return mapDBUser(row), nil
}

func (r *PostgresRepository) GetByID(ctx context.Context, id string) (User, error) {
	pgID, err := parsePGUUID(id)
	if err != nil {
		return User{}, ErrInvalidInput
	}

	row, err := r.queries.GetUserByID(ctx, pgID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return User{}, ErrNotFound
		}
		return User{}, ErrRepository
	}
	return mapDBUser(row), nil
}

func (r *PostgresRepository) GetByEmailNormalized(ctx context.Context, emailNormalized string) (User, error) {
	row, err := r.queries.GetUserByEmailNormalized(ctx, emailNormalized)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return User{}, ErrNotFound
		}
		return User{}, ErrRepository
	}
	return mapDBUser(row), nil
}

func (r *PostgresRepository) ActivatePending(ctx context.Context, id string, verifiedAtUTC time.Time) (User, error) {
	pgID, err := parsePGUUID(id)
	if err != nil {
		return User{}, ErrInvalidInput
	}

	row, err := r.queries.ActivatePendingUser(ctx, db.ActivatePendingUserParams{
		ID: pgID,
		EmailVerifiedAt: pgtype.Timestamptz{
			Time:  verifiedAtUTC.UTC(),
			Valid: true,
		},
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return User{}, ErrInvalidTransition
		}
		return User{}, ErrRepository
	}
	return mapDBUser(row), nil
}

func mapDBUser(u db.User) User {
	return User{
		ID:              formatPGUUID(u.ID),
		EmailNormalized: u.EmailNormalized,
		EmailVerifiedAt: timestamptzPtr(u.EmailVerifiedAt),
		Name:            u.Name,
		Status:          UserStatus(u.Status),
		LastLoginAt:     timestamptzPtr(u.LastLoginAt),
		DeletedAt:       timestamptzPtr(u.DeletedAt),
		CreatedAt:       u.CreatedAt.UTC(),
		UpdatedAt:       u.UpdatedAt.UTC(),
	}
}

func timestamptzPtr(ts pgtype.Timestamptz) *time.Time {
	if !ts.Valid {
		return nil
	}
	t := ts.Time.UTC()
	return &t
}

func parsePGUUID(raw string) (pgtype.UUID, error) {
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

func formatPGUUID(u pgtype.UUID) string {
	b := u.Bytes
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}
