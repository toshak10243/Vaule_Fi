package email

import (
	"bufio"
	"context"
	"errors"
	"net"
	"strings"
	"testing"
	"time"
)

func TestSMTPConfig_ValidationRejectsPlaintextAndMissingFields(t *testing.T) {
	base := SMTPConfig{
		Host:    "smtp.gmail.com",
		Port:    587,
		TLSMode: TLSModeStartTLS,
		User:    "sender@example.com",
		Pass:    "super-secret-app-pass",
		From:    "ValuFi <sender@example.com>",
		Timeout: 5 * time.Second,
	}

	if _, err := NewSMTPSender(base); err != nil {
		t.Fatalf("expected valid config, got %v", err)
	}

	badMode := base
	badMode.TLSMode = "none"
	if _, err := NewSMTPSender(badMode); err == nil {
		t.Fatalf("expected plaintext TLSMode=none to be rejected")
	}

	missingPass := base
	missingPass.Pass = ""
	if _, err := NewSMTPSender(missingPass); err == nil {
		t.Fatalf("expected empty SMTP_PASS to be rejected")
	}

	badFrom := base
	badFrom.From = "ValuFi <sender@example.com>\r\nBcc: evil@example.com"
	if _, err := NewSMTPSender(badFrom); err == nil || strings.Contains(err.Error(), "evil@example.com") {
		t.Fatalf("expected CRLF in SMTP_FROM to be rejected cleanly, got %v", err)
	}
}

func TestSMTPSender_RefusesServerWithoutSTARTTLS(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen failed: %v", err)
	}
	defer func() { _ = ln.Close() }()

	sawAuthOrData := make(chan bool, 1)
	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer func() { _ = conn.Close() }()
		_, _ = conn.Write([]byte("220 mock.local ESMTP\r\n"))
		scanner := bufio.NewScanner(conn)
		for scanner.Scan() {
			line := strings.ToUpper(scanner.Text())
			if strings.HasPrefix(line, "EHLO") || strings.HasPrefix(line, "HELO") {
				// Deliberately advertise NO STARTTLS extension.
				_, _ = conn.Write([]byte("250-mock.local\r\n250 SIZE 10485760\r\n"))
				continue
			}
			if strings.HasPrefix(line, "AUTH") || strings.HasPrefix(line, "MAIL") || strings.HasPrefix(line, "DATA") {
				sawAuthOrData <- true
				_, _ = conn.Write([]byte("500 nope\r\n"))
				return
			}
			_, _ = conn.Write([]byte("221 bye\r\n"))
			return
		}
	}()

	host, portStr, _ := net.SplitHostPort(ln.Addr().String())
	port := 0
	for i := 0; i < len(portStr); i++ {
		port = port*10 + int(portStr[i]-'0')
	}

	sender, err := NewSMTPSender(SMTPConfig{
		Host:    host,
		Port:    port,
		TLSMode: TLSModeStartTLS,
		User:    "user@example.com",
		Pass:    "must-never-leak-pass",
		From:    "ValuFi <user@example.com>",
		Timeout: 2 * time.Second,
	})
	if err != nil {
		t.Fatalf("NewSMTPSender failed: %v", err)
	}

	err = sender.SendVerificationOTP(context.Background(), VerificationEmail{
		To:        "alice@example.com",
		Name:      "Alice",
		Code:      "654321",
		ExpiresIn: 5 * time.Minute,
	})
	if !errors.Is(err, ErrDeliveryFailed) {
		t.Fatalf("expected ErrDeliveryFailed when STARTTLS absent, got %v", err)
	}
	if strings.Contains(err.Error(), "must-never-leak-pass") || strings.Contains(err.Error(), "654321") {
		t.Fatalf("error leaked secret or OTP: %v", err)
	}

	select {
	case <-sawAuthOrData:
		t.Fatalf("sender attempted AUTH/MAIL/DATA over unencrypted connection!")
	default:
	}
}

func TestBuildMIMEMessage_MultipartTextAndHTML(t *testing.T) {
	subject, textBody, htmlBody := RenderVerificationEmail(VerificationEmail{
		To:        "alice@example.com",
		Name:      "Alice",
		Code:      "123456",
		ExpiresIn: 5 * time.Minute,
	})
	raw, err := buildMIMEMessage("ValuFi <sender@example.com>", "alice@example.com", subject, textBody, htmlBody)
	if err != nil {
		t.Fatalf("buildMIMEMessage failed: %v", err)
	}
	out := string(raw)
	for _, want := range []string{"multipart/alternative", "text/plain", "text/html", "123456", "#0B3027", "Value Your Money"} {
		if !strings.Contains(out, want) {
			t.Fatalf("expected %q in MIME payload", want)
		}
	}
}
