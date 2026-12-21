package email

import (
	"fmt"
	"html"
	"math"
	"strings"
)

// RenderVerificationEmail produces responsive ValuFi-branded HTML and plain-text
// verification email bodies containing the OTP, expiry info, and security guidance.
func RenderVerificationEmail(msg VerificationEmail) (subject, textBody, htmlBody string) {
	minutes := int(math.Ceil(msg.ExpiresIn.Minutes()))
	if minutes < 1 {
		minutes = 1
	}

	greeting := "Hi,"
	if name := strings.TrimSpace(msg.Name); name != "" {
		greeting = fmt.Sprintf("Hi %s,", name)
	}

	subject = "Verify your email for ValuFi"
	textBody = fmt.Sprintf(
		"%s\n\nUse this verification code to confirm your email address for ValuFi:\n\n%s\n\n"+
			"This code expires in %d minute(s).\n\n"+
			"Security reminder: Never share this code with anyone. ValuFi will never ask for this code by phone or message.\n"+
			"If you did not request this code, you can safely ignore this email.\n\n"+
			"ValuFi — Value Your Money\n",
		greeting, msg.Code, minutes,
	)

	safeGreeting := html.EscapeString(greeting)
	safeCode := html.EscapeString(msg.Code)

	htmlBody = fmt.Sprintf(`<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:24px;background:#F3F8F5;font-family:-apple-system,Segoe UI,Roboto,Arial,sans-serif;color:#12261E;">
  <div style="max-width:520px;margin:0 auto;background:#FFFFFF;border:1px solid #D8E5DD;border-radius:16px;overflow:hidden;">
    <div style="background:#0B3027;padding:24px 28px;color:#FFFFFF;">
      <div style="font-size:22px;font-weight:700;letter-spacing:-0.01em;">ValuFi</div>
      <div style="font-size:13px;color:#B4F1D1;margin-top:4px;">Value Your Money</div>
    </div>
    <div style="padding:28px;">
      <p style="margin:0 0 12px;font-size:15px;">%s</p>
      <p style="margin:0 0 20px;font-size:15px;line-height:1.5;color:#526C61;">
        Enter the verification code below to confirm your email address:
      </p>
      <div style="background:#EAF2ED;border:1px solid #D8E5DD;border-radius:12px;padding:18px;text-align:center;font-size:32px;font-weight:700;letter-spacing:0.25em;color:#0B3027;">%s</div>
      <p style="margin:18px 0 12px;font-size:14px;color:#526C61;">
        This code expires in <strong>%d minute(s)</strong>.
      </p>
      <p style="margin:0;font-size:13px;line-height:1.5;color:#526C61;">
        <strong>Security reminder:</strong> Never share this code with anyone. If you did not request this verification, you can safely ignore this email.
      </p>
    </div>
  </div>
</body>
</html>`, safeGreeting, safeCode, minutes)

	return subject, textBody, htmlBody
}
