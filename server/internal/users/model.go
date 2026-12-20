package users

import (
	"errors"
	"time"
)

// UserStatus mirrors the users.status CHECK constraint in PostgreSQL.
type UserStatus string

const (
	StatusPendingVerification UserStatus = "pending_verification"
	StatusActive              UserStatus = "active"
	StatusDisabled            UserStatus = "disabled"
	StatusDeletionPending     UserStatus = "deletion_pending"
)

// User holds minimal passwordless identity lifecycle metadata.
// It intentionally contains NO passwords, NO local PINs, NO financial data,
// and NO optional profile attributes (deferred to profile module).
type User struct {
	ID              string
	EmailNormalized string
	EmailVerifiedAt *time.Time
	Name            string
	Status          UserStatus
	LastLoginAt     *time.Time
	DeletedAt       *time.Time
	CreatedAt       time.Time
	UpdatedAt       time.Time
}

// Sentinel errors returned by the users domain. Error text never echoes PII.
var (
	ErrInvalidInput       = errors.New("invalid identity input")
	ErrNotFound           = errors.New("user not found")
	ErrEmailAlreadyExists = errors.New("email is already registered")
	ErrInvalidTransition  = errors.New("invalid account status transition")
	ErrRepository         = errors.New("identity repository error")
)

// FieldValidationError provides sanitized field-level validation metadata.
type FieldValidationError struct {
	Fields map[string]string
}

func (e *FieldValidationError) Error() string {
	return ErrInvalidInput.Error()
}

func (e *FieldValidationError) Unwrap() error {
	return ErrInvalidInput
}
