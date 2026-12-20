package users

import (
	"context"
	"errors"
	"time"
)

// RegisterInput holds minimal signup fields for passwordless identity creation.
type RegisterInput struct {
	Name  string
	Email string
}

// RegisterResult returns the pending user without activating it or issuing tokens.
type RegisterResult struct {
	User    User
	Created bool
}

// RegistrationService enforces identity validation, normalization, safe duplicate
// handling, and non-activating pending-verification creation.
type RegistrationService struct {
	repo  Repository
	clock func() time.Time
	newID func() (string, error)
}

func NewRegistrationService(repo Repository, clock func() time.Time, newID func() (string, error)) *RegistrationService {
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	if newID == nil {
		newID = NewUUIDv4
	}
	return &RegistrationService{
		repo:  repo,
		clock: clock,
		newID: newID,
	}
}

// RegisterPending validates inputs and persists a pending_verification user.
//
// Security guarantees:
//   - Never activates an unverified account.
//   - Safe under concurrent duplicate submissions: if the email already exists
//     in pending_verification, returns that record (Created=false); otherwise
//     returns ErrEmailAlreadyExists without leaking PII.
func (s *RegistrationService) RegisterPending(ctx context.Context, input RegisterInput) (RegisterResult, error) {
	fields := map[string]string{}

	name, nameErr := NormalizeName(input.Name)
	if nameErr != nil {
		var fv *FieldValidationError
		if errors.As(nameErr, &fv) {
			for k, v := range fv.Fields {
				fields[k] = v
			}
		} else {
			fields["name"] = "Invalid name."
		}
	}

	emailNorm, emailErr := NormalizeEmail(input.Email)
	if emailErr != nil {
		var fv *FieldValidationError
		if errors.As(emailErr, &fv) {
			for k, v := range fv.Fields {
				fields[k] = v
			}
		} else {
			fields["email"] = "Enter a valid email address."
		}
	}

	if len(fields) > 0 {
		return RegisterResult{}, &FieldValidationError{Fields: fields}
	}

	id, err := s.newID()
	if err != nil {
		return RegisterResult{}, ErrRepository
	}

	user, err := s.repo.CreatePending(ctx, id, emailNorm, name, s.clock().UTC())
	if err == nil {
		return RegisterResult{User: user, Created: true}, nil
	}
	if !errors.Is(err, ErrEmailAlreadyExists) {
		return RegisterResult{}, err
	}

	existing, lookupErr := s.repo.GetByEmailNormalized(ctx, emailNorm)
	if lookupErr != nil {
		return RegisterResult{}, lookupErr
	}
	if existing.Status == StatusPendingVerification {
		return RegisterResult{User: existing, Created: false}, nil
	}
	return RegisterResult{}, ErrEmailAlreadyExists
}

// ActivatePending transitions a pending_verification account to active once
// email ownership has been verified (used by Module B's OTP verification flow).
func (s *RegistrationService) ActivatePending(ctx context.Context, userID string) (User, error) {
	if userID == "" {
		return User{}, ErrInvalidInput
	}
	return s.repo.ActivatePending(ctx, userID, s.clock().UTC())
}
