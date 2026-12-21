package email

import (
	"context"
	"sync"
)

// FakeSender is a thread-safe in-memory email sender for automated tests and
// local development ONLY. It never logs OTPs or sends live network emails.
type FakeSender struct {
	mu       sync.Mutex
	messages []VerificationEmail
	Err      error
}

func NewFakeSender() *FakeSender {
	return &FakeSender{}
}

func (f *FakeSender) SendVerificationOTP(ctx context.Context, msg VerificationEmail) error {
	if err := ctx.Err(); err != nil {
		return ErrDeliveryFailed
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.Err != nil {
		return ErrDeliveryFailed
	}
	f.messages = append(f.messages, msg)
	return nil
}

// Messages returns a copy of captured messages for test assertions only.
func (f *FakeSender) Messages() []VerificationEmail {
	f.mu.Lock()
	defer f.mu.Unlock()
	out := make([]VerificationEmail, len(f.messages))
	copy(out, f.messages)
	return out
}
