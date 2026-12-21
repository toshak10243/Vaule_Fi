package adminauth

import (
	"context"
	"strings"
	"time"

	db "valufi/server/db/generated"
)

// ProvisionAdmin creates an active administrator account with an Argon2id password hash.
// Must only be called from a controlled CLI command or an authorized super_admin workflow.
func (s *Service) ProvisionAdmin(ctx context.Context, email, displayName, password, role string) (db.AdminUser, error) {
	normEmail := strings.ToLower(strings.TrimSpace(email))
	if normEmail == "" || strings.TrimSpace(displayName) == "" {
		return db.AdminUser{}, ErrInvalidCreds
	}
	if role != RoleSuperAdmin && role != RoleSupportAdmin && role != RoleAuditViewer {
		return db.AdminUser{}, ErrForbidden
	}
	hash, err := HashPassword(password)
	if err != nil {
		return db.AdminUser{}, err
	}
	return s.q.CreateAdminUser(ctx, db.CreateAdminUserParams{
		Email:        normEmail,
		DisplayName:  strings.TrimSpace(displayName),
		PasswordHash: hash,
		Role:         role,
	})
}

// AuthenticatePrimary verifies email + Argon2id password for an active administrator
// and creates a short-lived pending MFA transaction. It NEVER issues a session.
func (s *Service) AuthenticatePrimary(ctx context.Context, email, password string) (authTxID string, adminUserID string, err error) {
	normEmail := strings.ToLower(strings.TrimSpace(email))
	if normEmail == "" || password == "" {
		return "", "", ErrInvalidCreds
	}
	user, err := s.q.GetAdminUserByEmail(ctx, normEmail)
	if err != nil || user.Status != "active" {
		return "", "", ErrInvalidCreds
	}
	ok, err := VerifyPassword(password, user.PasswordHash)
	if err != nil || !ok {
		return "", "", ErrInvalidCreds
	}
	now := s.clock().UTC()
	txRow, err := s.q.CreateAdminAuthTransaction(ctx, db.CreateAdminAuthTransactionParams{
		AdminUserID:       user.ID,
		PrimaryVerifiedAt: now,
		ExpiresAt:         now.Add(DefaultAuthTxTTL),
	})
	if err != nil {
		return "", "", err
	}
	return txRow.ID.String(), user.ID.String(), nil
}

// Dummy usage guard for time import check if needed.
var _ = time.UTC
