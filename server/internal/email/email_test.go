package email

import (
	"context"
	"strings"
	"testing"
	"time"
)

func TestRenderVerificationEmail_ContainsBrandingCodeExpiryAndEscapesHTML(t *testing.T) {
	subject, textBody, htmlBody := RenderVerificationEmail(VerificationEmail{
		To:        "alice@example.com",
		Name:      "<script>alert(1)</script>",
		Code:      "482910",
		ExpiresIn: 5 * time.Minute,
	})

	if !strings.Contains(subject, "ValuFi") {
		t.Fatalf("expected ValuFi in subject, got %q", subject)
	}
	if !strings.Contains(textBody, "482910") || !strings.Contains(textBody, "5 minute") {
		t.Fatalf("expected OTP and expiry in text body")
	}
	if strings.Contains(htmlBody, "<script>") {
		t.Fatalf("HTML body failed to escape user name")
	}
	if !strings.Contains(htmlBody, "482910") || !strings.Contains(htmlBody, "#0B3027") {
		t.Fatalf("expected OTP and Brand Kit color in HTML body")
	}
}

func TestFakeSender_CapturesAndRespectsError(t *testing.T) {
	fake := NewFakeSender()
	if err := fake.SendVerificationOTP(context.Background(), VerificationEmail{To: "a@b.com", Code: "111111"}); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(fake.Messages()) != 1 {
		t.Fatalf("expected 1 captured message")
	}

	fake.Err = ErrDeliveryFailed
	if err := fake.SendVerificationOTP(context.Background(), VerificationEmail{To: "a@b.com", Code: "222222"}); err == nil {
		t.Fatalf("expected sanitized delivery error")
	}
}
