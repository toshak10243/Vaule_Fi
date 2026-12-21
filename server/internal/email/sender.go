package email

import (
	"context"
	"errors"
	"time"
)

// ErrDeliveryFailed is a sanitized error returned when an email provider fails.
// Underlying provider payloads or OTP codes must never be attached.
var ErrDeliveryFailed = errors.New("verification email delivery failed")

// VerificationEmail contains the transient payload required to deliver a single OTP.
// Callers must never log, persist in plaintext, or expose Code in HTTP responses.
type VerificationEmail struct {
	To        string
	Name      string
	Code      string
	ExpiresIn time.Duration
}

// Sender abstracts transactional email delivery with context timeouts.
type Sender interface {
	SendVerificationOTP(ctx context.Context, msg VerificationEmail) error
}
