package config

import (
	"strings"
	"testing"
	"time"
)

func mapLookup(values map[string]string) func(string) (string, bool) {
	return func(key string) (string, bool) {
		v, ok := values[key]
		return v, ok
	}
}

func TestLoadFromLookup_Defaults(t *testing.T) {
	cfg, err := LoadFromLookup(mapLookup(map[string]string{
		"DATABASE_URL": "postgres://valufi_user:supersecret@127.0.0.1:5432/valufi_dev?sslmode=disable",
	}))
	if err != nil {
		t.Fatalf("expected valid config, got error: %v", err)
	}

	if cfg.AppEnv != EnvDevelopment {
		t.Fatalf("expected AppEnv %q, got %q", EnvDevelopment, cfg.AppEnv)
	}
	if cfg.GinMode != "debug" {
		t.Fatalf("expected GinMode debug, got %q", cfg.GinMode)
	}
	if cfg.Port != 8080 {
		t.Fatalf("expected Port 8080, got %d", cfg.Port)
	}
	if cfg.LogLevel != "debug" {
		t.Fatalf("expected LogLevel debug, got %q", cfg.LogLevel)
	}
	if cfg.DBMaxConns != 10 || cfg.DBMinConns != 1 {
		t.Fatalf("unexpected pool defaults: max=%d min=%d", cfg.DBMaxConns, cfg.DBMinConns)
	}
	if cfg.HTTPShutdownTimeout != 10*time.Second {
		t.Fatalf("unexpected shutdown timeout: %v", cfg.HTTPShutdownTimeout)
	}
	if got := cfg.RedactedDBHost(); got != "127.0.0.1:5432/valufi_dev" {
		t.Fatalf("expected redacted DB host without credentials, got %q", got)
	}
}

func TestLoadFromLookup_ProductionMode(t *testing.T) {
	cfg, err := LoadFromLookup(mapLookup(map[string]string{
		"APP_ENV":            "production",
		"PORT":               "9090",
		"DATABASE_URL":       "postgresql://prod_user:pw@db.internal:5432/valufi?sslmode=require",
		"ALLOWED_ORIGINS":    "https://admin.valufi.example, https://app.valufi.example",
		"OTP_HMAC_SECRET":    "0123456789abcdef0123456789abcdef",
		"JWT_SIGNING_SECRET": "fedcba9876543210fedcba9876543210",
		"EMAIL_PROVIDER":     "resend",
	}))
	if err != nil {
		t.Fatalf("expected valid prod config, got error: %v", err)
	}
	if cfg.GinMode != "release" {
		t.Fatalf("expected release mode in production, got %q", cfg.GinMode)
	}
	if cfg.LogLevel != "info" {
		t.Fatalf("expected info log level in production, got %q", cfg.LogLevel)
	}
	if len(cfg.AllowedOrigins) != 2 {
		t.Fatalf("expected 2 allowed origins, got %v", cfg.AllowedOrigins)
	}
}

func TestLoadFromLookup_ValidationErrors(t *testing.T) {
	tests := []struct {
		name      string
		env       map[string]string
		wantSub   string
		forbidSub string
	}{
		{
			name:    "missing database url",
			env:     map[string]string{},
			wantSub: "DATABASE_URL is required",
		},
		{
			name: "invalid scheme",
			env: map[string]string{
				"DATABASE_URL": "mysql://user:secret-pass@localhost:3306/db",
			},
			wantSub:   "DATABASE_URL must use postgres://",
			forbidSub: "secret-pass",
		},
		{
			name: "malformed database url does not leak secret",
			env: map[string]string{
				"DATABASE_URL": "postgres://user:my-ultra-secret@bad host:5432/db",
			},
			wantSub:   "DATABASE_URL is not a valid URL",
			forbidSub: "my-ultra-secret",
		},
		{
			name: "invalid app env",
			env: map[string]string{
				"APP_ENV":      "banana",
				"DATABASE_URL": "postgres://u:p@localhost:5432/valufi_dev",
			},
			wantSub: "invalid APP_ENV",
		},
		{
			name: "invalid port range",
			env: map[string]string{
				"PORT":         "70000",
				"DATABASE_URL": "postgres://u:p@localhost:5432/valufi_dev",
			},
			wantSub: "invalid PORT",
		},
		{
			name: "min conns greater than max conns",
			env: map[string]string{
				"DB_MAX_CONNS": "2",
				"DB_MIN_CONNS": "5",
				"DATABASE_URL": "postgres://u:p@localhost:5432/valufi_dev",
			},
			wantSub: "DB_MIN_CONNS cannot exceed DB_MAX_CONNS",
		},
		{
			name: "invalid duration",
			env: map[string]string{
				"DB_CONNECT_TIMEOUT": "not-a-duration",
				"DATABASE_URL":       "postgres://u:p@localhost:5432/valufi_dev",
			},
			wantSub: "invalid duration for DB_CONNECT_TIMEOUT",
		},
		{
			name: "wildcard origin rejected in production",
			env: map[string]string{
				"APP_ENV":         "production",
				"ALLOWED_ORIGINS": "*",
				"DATABASE_URL":    "postgres://u:p@localhost:5432/valufi",
				"OTP_HMAC_SECRET": "0123456789abcdef0123456789abcdef",
				"EMAIL_PROVIDER":  "resend",
			},
			wantSub: "invalid origin in ALLOWED_ORIGINS",
		},
		{
			name: "fake email provider rejected in staging",
			env: map[string]string{
				"APP_ENV":         "staging",
				"DATABASE_URL":    "postgres://u:p@localhost:5432/valufi_staging",
				"OTP_HMAC_SECRET": "0123456789abcdef0123456789abcdef",
				"EMAIL_PROVIDER":  "fake",
			},
			wantSub: "EMAIL_PROVIDER cannot be empty or fake",
		},
		{
			name: "fake email provider rejected in production",
			env: map[string]string{
				"APP_ENV":         "production",
				"DATABASE_URL":    "postgres://u:p@localhost:5432/valufi",
				"OTP_HMAC_SECRET": "0123456789abcdef0123456789abcdef",
				"EMAIL_PROVIDER":  "fake",
			},
			wantSub: "EMAIL_PROVIDER cannot be empty or fake",
		},
		{
			name: "weak otp secret rejected in production",
			env: map[string]string{
				"APP_ENV":         "production",
				"DATABASE_URL":    "postgres://u:p@localhost:5432/valufi",
				"OTP_HMAC_SECRET": "too-short",
				"EMAIL_PROVIDER":  "resend",
			},
			wantSub: "OTP_HMAC_SECRET must be at least 32 bytes",
		},
		{
			name: "smtp provider requires credentials and disallows plaintext",
			env: map[string]string{
				"APP_ENV":        "development",
				"DATABASE_URL":   "postgres://u:p@localhost:5432/valufi_dev",
				"EMAIL_PROVIDER": "smtp",
				"SMTP_TLS_MODE":  "none",
			},
			wantSub: "SMTP_TLS_MODE must be starttls or tls",
		},
		{
			name: "smtp provider rejects missing host/user/pass/from",
			env: map[string]string{
				"APP_ENV":        "development",
				"DATABASE_URL":   "postgres://u:p@localhost:5432/valufi_dev",
				"EMAIL_PROVIDER": "smtp",
			},
			wantSub: "SMTP_HOST is required",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := LoadFromLookup(mapLookup(tc.env))
			if err == nil {
				t.Fatalf("expected error containing %q, got nil", tc.wantSub)
			}
			msg := err.Error()
			if !strings.Contains(msg, tc.wantSub) {
				t.Fatalf("expected error containing %q, got %q", tc.wantSub, msg)
			}
			if tc.forbidSub != "" && strings.Contains(msg, tc.forbidSub) {
				t.Fatalf("error message leaked sensitive substring %q: %q", tc.forbidSub, msg)
			}
		})
	}
}
