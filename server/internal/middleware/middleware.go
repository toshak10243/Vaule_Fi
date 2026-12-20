package middleware

import (
	"crypto/rand"
	"encoding/hex"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

// RequestID attaches a validated incoming X-Request-ID or generates a CSPRNG ID.
func RequestID() gin.HandlerFunc {
	return func(c *gin.Context) {
		reqID := strings.TrimSpace(c.GetHeader(httpx.RequestIDHeader))
		if !isSafeRequestID(reqID) {
			reqID = newRequestID()
		}
		c.Set(httpx.RequestIDContextKey, reqID)
		c.Writer.Header().Set(httpx.RequestIDHeader, reqID)
		c.Next()
	}
}

// SafeLogger emits structured access logs without query strings, headers, cookies, or bodies.
func SafeLogger(logger *slog.Logger) gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()

		path := c.FullPath()
		if path == "" {
			path = "unmatched"
		}

		status := c.Writer.Status()
		latencyMS := time.Since(start).Milliseconds()

		attrs := []slog.Attr{
			slog.String("request_id", httpx.RequestID(c)),
			slog.String("method", c.Request.Method),
			slog.String("route", path),
			slog.Int("status", status),
			slog.Int64("latency_ms", latencyMS),
			slog.String("client_ip", c.ClientIP()),
		}

		level := slog.LevelInfo
		if status >= http.StatusInternalServerError {
			level = slog.LevelError
		} else if status >= http.StatusBadRequest {
			level = slog.LevelWarn
		}

		logger.LogAttrs(c.Request.Context(), level, "http_request", attrs...)
	}
}

// Recovery catches panics, logs safely without dumping secrets/request bodies,
// and writes a centralized 500 JSON response.
func Recovery(logger *slog.Logger) gin.HandlerFunc {
	return func(c *gin.Context) {
		defer func() {
			if rec := recover(); rec != nil {
				logger.LogAttrs(c.Request.Context(), slog.LevelError, "http_panic_recovered",
					slog.String("request_id", httpx.RequestID(c)),
					slog.String("method", c.Request.Method),
					slog.String("route", c.FullPath()),
				)
				if !c.Writer.Written() {
					httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
				}
				c.Abort()
			}
		}()
		c.Next()
	}
}

// SecurityHeaders applies baseline non-caching and anti-sniffing headers for API responses.
func SecurityHeaders() gin.HandlerFunc {
	return func(c *gin.Context) {
		h := c.Writer.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("Cache-Control", "no-store")
		c.Next()
	}
}

func isSafeRequestID(s string) bool {
	if len(s) == 0 || len(s) > 64 {
		return false
	}
	for i := 0; i < len(s); i++ {
		ch := s[i]
		isAlphaNum := (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')
		if !isAlphaNum && ch != '-' && ch != '_' {
			return false
		}
	}
	return true
}

func newRequestID() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "req-fallback"
	}
	return hex.EncodeToString(b[:])
}
