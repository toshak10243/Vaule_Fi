package logging

import (
	"io"
	"log/slog"
	"os"
	"strings"
)

const redactedValue = "[REDACTED]"

var sensitiveKeys = []string{
	"password",
	"passwd",
	"secret",
	"token",
	"authorization",
	"cookie",
	"set-cookie",
	"database_url",
	"dsn",
	"api_key",
	"apikey",
	"private_key",
	"otp",
	"pin",
	"cvv",
	"pan",
	"credential",
}

// New creates a structured slog.Logger with automatic redaction of sensitive keys.
func New(env, level string) *slog.Logger {
	return NewWithWriter(os.Stdout, env, level)
}

// NewWithWriter creates a structured logger writing to w with automatic redaction.
func NewWithWriter(w io.Writer, env, level string) *slog.Logger {
	opts := &slog.HandlerOptions{
		Level:       parseLevel(level),
		ReplaceAttr: RedactAttr,
	}

	var handler slog.Handler
	if strings.EqualFold(env, "development") {
		handler = slog.NewTextHandler(w, opts)
	} else {
		handler = slog.NewJSONHandler(w, opts)
	}

	return slog.New(handler)
}

// RedactAttr replaces values of sensitive attribute keys with [REDACTED].
func RedactAttr(_ []string, a slog.Attr) slog.Attr {
	key := strings.ToLower(strings.TrimSpace(a.Key))
	for _, sensitive := range sensitiveKeys {
		if strings.Contains(key, sensitive) {
			return slog.String(a.Key, redactedValue)
		}
	}
	return a
}

func parseLevel(level string) slog.Level {
	switch strings.ToLower(strings.TrimSpace(level)) {
	case "debug":
		return slog.LevelDebug
	case "warn":
		return slog.LevelWarn
	case "error":
		return slog.LevelError
	default:
		return slog.LevelInfo
	}
}
