package email

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/hex"
	"errors"
	"fmt"
	"net"
	"net/mail"
	"net/smtp"
	"strings"
	"time"
)

const (
	TLSModeStartTLS = "starttls"
	TLSModeImplicit = "tls"
)

// SMTPConfig holds validated configuration for encrypted SMTP delivery.
// Pass must never be logged or included in error messages.
type SMTPConfig struct {
	Host    string
	Port    int
	TLSMode string
	User    string
	Pass    string
	From    string
	Timeout time.Duration
}

// Validate checks SMTP configuration invariants without exposing credentials.
func (c SMTPConfig) Validate() error {
	if strings.TrimSpace(c.Host) == "" {
		return errors.New("SMTP_HOST is required")
	}
	if c.Port < 1 || c.Port > 65535 {
		return errors.New("SMTP_PORT must be between 1 and 65535")
	}
	mode := strings.ToLower(strings.TrimSpace(c.TLSMode))
	if mode != TLSModeStartTLS && mode != TLSModeImplicit {
		return errors.New("SMTP_TLS_MODE must be starttls or tls (plaintext is not allowed)")
	}
	if strings.TrimSpace(c.User) == "" {
		return errors.New("SMTP_USER is required")
	}
	if c.Pass == "" {
		return errors.New("SMTP_PASS is required")
	}
	if _, err := parseEnvelopeAddress(c.From); err != nil {
		return errors.New("SMTP_FROM must be a valid email address")
	}
	return nil
}

// SMTPSender delivers ValuFi verification emails over encrypted SMTP
// (mandatory STARTTLS on port 587 or implicit TLS on port 465).
// Plaintext fallback is never permitted.
type SMTPSender struct {
	cfg       SMTPConfig
	fromAddr  string
	tlsConfig *tls.Config
}

// NewSMTPSender constructs a validated SMTPSender enforcing TLS 1.2+ and
// standard system certificate verification.
func NewSMTPSender(cfg SMTPConfig) (*SMTPSender, error) {
	if err := cfg.Validate(); err != nil {
		return nil, err
	}
	fromAddr, err := parseEnvelopeAddress(cfg.From)
	if err != nil {
		return nil, errors.New("SMTP_FROM must be a valid email address")
	}
	cfg.TLSMode = strings.ToLower(strings.TrimSpace(cfg.TLSMode))
	cfg.Host = strings.TrimSpace(cfg.Host)
	if cfg.Timeout <= 0 {
		cfg.Timeout = 15 * time.Second
	}

	return &SMTPSender{
		cfg:      cfg,
		fromAddr: fromAddr,
		tlsConfig: &tls.Config{
			ServerName: cfg.Host,
			MinVersion: tls.VersionTLS12,
		},
	}, nil
}

// SendVerificationOTP sends a responsive ValuFi multipart/alternative email
// over TLS-verified SMTP. All underlying errors are sanitized to ErrDeliveryFailed.
func (s *SMTPSender) SendVerificationOTP(ctx context.Context, msg VerificationEmail) error {
	toAddr, err := parseEnvelopeAddress(msg.To)
	if err != nil {
		return ErrDeliveryFailed
	}

	subject, textBody, htmlBody := RenderVerificationEmail(msg)
	if containsCRLF(subject) || containsCRLF(s.cfg.From) || containsCRLF(toAddr) {
		return ErrDeliveryFailed
	}

	payload, err := buildMIMEMessage(s.cfg.From, toAddr, subject, textBody, htmlBody)
	if err != nil {
		return ErrDeliveryFailed
	}

	sendCtx := ctx
	if _, hasDeadline := ctx.Deadline(); !hasDeadline {
		var cancel context.CancelFunc
		sendCtx, cancel = context.WithTimeout(ctx, s.cfg.Timeout)
		defer cancel()
	}

	addr := net.JoinHostPort(s.cfg.Host, fmt.Sprintf("%d", s.cfg.Port))
	client, conn, err := s.dialSMTP(sendCtx, addr)
	if err != nil {
		return ErrDeliveryFailed
	}
	defer func() {
		_ = client.Close()
		_ = conn.Close()
	}()

	if deadline, ok := sendCtx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	}

	auth := smtp.PlainAuth("", s.cfg.User, s.cfg.Pass, s.cfg.Host)
	if err := client.Auth(auth); err != nil {
		return ErrDeliveryFailed
	}
	if err := client.Mail(s.fromAddr); err != nil {
		return ErrDeliveryFailed
	}
	if err := client.Rcpt(toAddr); err != nil {
		return ErrDeliveryFailed
	}

	wc, err := client.Data()
	if err != nil {
		return ErrDeliveryFailed
	}
	if _, err := wc.Write(payload); err != nil {
		_ = wc.Close()
		return ErrDeliveryFailed
	}
	if err := wc.Close(); err != nil {
		return ErrDeliveryFailed
	}
	_ = client.Quit()
	return nil
}

func (s *SMTPSender) dialSMTP(ctx context.Context, addr string) (*smtp.Client, net.Conn, error) {
	dialer := &net.Dialer{Timeout: s.cfg.Timeout}

	if s.cfg.TLSMode == TLSModeImplicit {
		tlsDialer := &tls.Dialer{
			NetDialer: dialer,
			Config:    s.tlsConfig.Clone(),
		}
		conn, err := tlsDialer.DialContext(ctx, "tcp", addr)
		if err != nil {
			return nil, nil, err
		}
		if deadline, ok := ctx.Deadline(); ok {
			_ = conn.SetDeadline(deadline)
		}
		client, err := smtp.NewClient(conn, s.cfg.Host)
		if err != nil {
			_ = conn.Close()
			return nil, nil, err
		}
		return client, conn, nil
	}

	// Mandatory STARTTLS: refuse plaintext fallback if the server does not advertise STARTTLS.
	conn, err := dialer.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, nil, err
	}
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	}
	client, err := smtp.NewClient(conn, s.cfg.Host)
	if err != nil {
		_ = conn.Close()
		return nil, nil, err
	}
	if ok, _ := client.Extension("STARTTLS"); !ok {
		_ = client.Close()
		_ = conn.Close()
		return nil, nil, errors.New("server does not support STARTTLS")
	}
	if err := client.StartTLS(s.tlsConfig.Clone()); err != nil {
		_ = client.Close()
		_ = conn.Close()
		return nil, nil, err
	}
	return client, conn, nil
}

func buildMIMEMessage(fromHeader, toAddr, subject, textBody, htmlBody string) ([]byte, error) {
	var b [12]byte
	if _, err := rand.Read(b[:]); err != nil {
		return nil, err
	}
	boundary := "valufi-" + hex.EncodeToString(b[:])

	var buf bytes.Buffer
	fmt.Fprintf(&buf, "From: %s\r\n", fromHeader)
	fmt.Fprintf(&buf, "To: %s\r\n", toAddr)
	fmt.Fprintf(&buf, "Subject: %s\r\n", subject)
	buf.WriteString("MIME-Version: 1.0\r\n")
	fmt.Fprintf(&buf, "Content-Type: multipart/alternative; boundary=\"%s\"\r\n", boundary)
	buf.WriteString("\r\n")

	fmt.Fprintf(&buf, "--%s\r\n", boundary)
	buf.WriteString("Content-Type: text/plain; charset=\"UTF-8\"\r\n")
	buf.WriteString("Content-Transfer-Encoding: 8bit\r\n\r\n")
	buf.WriteString(textBody)
	buf.WriteString("\r\n")

	fmt.Fprintf(&buf, "--%s\r\n", boundary)
	buf.WriteString("Content-Type: text/html; charset=\"UTF-8\"\r\n")
	buf.WriteString("Content-Transfer-Encoding: 8bit\r\n\r\n")
	buf.WriteString(htmlBody)
	buf.WriteString("\r\n")

	fmt.Fprintf(&buf, "--%s--\r\n", boundary)
	return buf.Bytes(), nil
}

func parseEnvelopeAddress(raw string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || containsCRLF(trimmed) {
		return "", errors.New("invalid address")
	}
	addr, err := mail.ParseAddress(trimmed)
	if err != nil || addr.Address == "" || containsCRLF(addr.Address) {
		return "", errors.New("invalid address")
	}
	return addr.Address, nil
}

func containsCRLF(s string) bool {
	return strings.ContainsAny(s, "\r\n")
}
