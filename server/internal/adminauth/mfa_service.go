package adminauth

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	db "valufi/server/db/generated"
)

const (
	DefaultAuthTxTTL = 5 * time.Minute
	TOTPPeriodSec    = int64(30)
)

var (
	ErrTOTPReplayRejected = errors.New("totp code already used or older time step")
	ErrAuthTxExpired      = errors.New("admin authentication transaction expired or consumed")
	ErrAuthTxMaxAttempts  = errors.New("maximum mfa attempts exceeded")
)

// matchTOTPStep checks the 30s time step with +/-1 skew and returns the matched step number.
func matchTOTPStep(code, secret string, now time.Time) (int64, bool) {
	baseStep := now.UTC().Unix() / TOTPPeriodSec
	for _, offset := range []int64{0, -1, 1} {
		candidateTime := time.Unix((baseStep+offset)*TOTPPeriodSec, 0).UTC()
		if ValidateTOTPCode(code, secret, candidateTime) {
			return baseStep + offset, true
		}
	}
	return 0, false
}

// BeginTOTPEnrollment creates a CSPRNG secret, encrypts it with AES-256-GCM, and stores it pending confirmation.
func (s *Service) BeginTOTPEnrollment(ctx context.Context, encKey []byte, adminUserID, accountEmail string) (otpauthURI string, err error) {
	secret, uri, err := GenerateTOTPSecret(accountEmail)
	if err != nil {
		return "", err
	}
	encrypted, err := EncryptTOTPSecret(encKey, secret)
	if err != nil {
		return "", err
	}
	var uid pgtype.UUID
	if err := uid.Scan(adminUserID); err != nil {
		return "", ErrUnauthorized
	}
	// Reject replacing an already confirmed TOTP credential.
	var alreadyConfirmed bool
	if err := s.pool.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM admin_totp_credentials
			WHERE admin_user_id = $1 AND confirmed_at IS NOT NULL
		)
	`, uid).Scan(&alreadyConfirmed); err != nil {
		return "", err
	}
	if alreadyConfirmed {
		return "", ErrForbidden
	}
	if _, err := s.q.UpsertPendingTOTPCredential(ctx, db.UpsertPendingTOTPCredentialParams{
		AdminUserID:     uid,
		EncryptedSecret: encrypted,
		UpdatedAt:       s.clock().UTC(),
	}); err != nil {
		return "", err
	}
	return uri, nil
}

// ConfirmTOTPEnrollment verifies the first TOTP code and atomically activates the credential.
func (s *Service) ConfirmTOTPEnrollment(ctx context.Context, encKey []byte, adminUserID, code string) error {
	var uid pgtype.UUID
	if err := uid.Scan(adminUserID); err != nil {
		return ErrUnauthorized
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	qtx := s.q.WithTx(tx)

	row, err := qtx.GetTOTPCredentialForUpdate(ctx, uid)
	if err != nil {
		return ErrInvalidTOTPCode
	}
	secret, err := DecryptTOTPSecret(encKey, row.EncryptedSecret)
	if err != nil {
		return err
	}
	now := s.clock().UTC()
	step, ok := matchTOTPStep(code, secret, now)
	if !ok {
		return ErrInvalidTOTPCode
	}
	if _, err := qtx.ConfirmTOTPCredential(ctx, db.ConfirmTOTPCredentialParams{
		AdminUserID:      uid,
		ConfirmedAt:      pgtype.Timestamptz{Time: now, Valid: true},
		LastAcceptedStep: step,
	}); err != nil {
		return ErrInvalidTOTPCode
	}
	return tx.Commit(ctx)
}

// CompleteMFAAndIssueSession validates the TOTP code against a pending auth transaction,
// atomically guards against time-step replay, consumes the transaction, and issues an admin session.
// Failed attempts are committed even when returning an error.
func (s *Service) CompleteMFAAndIssueSession(ctx context.Context, encKey []byte, authTxID, code string) (string, error) {
	var txID pgtype.UUID
	if err := txID.Scan(authTxID); err != nil {
		return "", ErrAuthTxExpired
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return "", err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	qtx := s.q.WithTx(tx)

	now := s.clock().UTC()
	authTx, err := qtx.GetAdminAuthTransactionForUpdate(ctx, txID)
	if err != nil || authTx.ConsumedAt.Valid || !authTx.ExpiresAt.After(now) {
		return "", ErrAuthTxExpired
	}
	if authTx.Attempts >= authTx.MaxAttempts {
		return "", ErrAuthTxMaxAttempts
	}

	cred, err := qtx.GetTOTPCredentialForUpdate(ctx, authTx.AdminUserID)
	if err != nil || !cred.ConfirmedAt.Valid {
		_, _ = qtx.IncrementAdminAuthTxAttempts(ctx, txID)
		_ = tx.Commit(ctx)
		return "", ErrInvalidTOTPCode
	}
	secret, err := DecryptTOTPSecret(encKey, cred.EncryptedSecret)
	if err != nil {
		return "", err
	}
	step, ok := matchTOTPStep(code, secret, now)
	if !ok {
		_, _ = qtx.IncrementAdminAuthTxAttempts(ctx, txID)
		_ = tx.Commit(ctx)
		return "", ErrInvalidTOTPCode
	}
	if _, err := qtx.AcceptTOTPStep(ctx, db.AcceptTOTPStepParams{
		AdminUserID:      authTx.AdminUserID,
		LastAcceptedStep: step,
		UpdatedAt:        now,
	}); err != nil {
		_, _ = qtx.IncrementAdminAuthTxAttempts(ctx, txID)
		_ = tx.Commit(ctx)
		return "", ErrTOTPReplayRejected
	}
	if _, err := qtx.ConsumeAdminAuthTransaction(ctx, db.ConsumeAdminAuthTransactionParams{
		ID:         txID,
		ConsumedAt: pgtype.Timestamptz{Time: now, Valid: true},
	}); err != nil {
		return "", ErrAuthTxExpired
	}
	// Create the admin session inside the SAME transaction so any DB failure
	// atomically rolls back both TOTP replay state and auth transaction consumption.
	raw, digest, err := GenerateAdminToken()
	if err != nil {
		return "", err
	}
	if _, err := qtx.CreateAdminSession(ctx, db.CreateAdminSessionParams{
		AdminUserID:   authTx.AdminUserID,
		TokenDigest:   digest,
		MfaVerifiedAt: now,
		ExpiresAt:     now.Add(s.sessionTTL),
	}); err != nil {
		return "", err
	}
	if err := tx.Commit(ctx); err != nil {
		return "", err
	}
	return raw, nil
}
