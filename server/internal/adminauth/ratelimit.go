package adminauth

import (
	"context"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

const (
	DefaultMaxLoginAttemptsPerAccount = 10
	DefaultMaxLoginAttemptsPerIP      = 30
	DefaultLoginRateLimitWindow       = 15 * time.Minute
)

var ErrRateLimited = errors.New("too many login attempts")

// CheckAndRecordLoginAttempt enforces PostgreSQL-backed, advisory-locked
// account and IP rate limits BEFORE expensive Argon2id verification.
func (s *Service) CheckAndRecordLoginAttempt(ctx context.Context, email, clientIP string, maxPerAccount, maxPerIP int, window time.Duration) error {
	normEmail := strings.ToLower(strings.TrimSpace(email))
	ip := strings.TrimSpace(clientIP)
	if ip == "" {
		ip = "unknown"
	}
	if maxPerAccount <= 0 {
		maxPerAccount = DefaultMaxLoginAttemptsPerAccount
	}
	if maxPerIP <= 0 {
		maxPerIP = DefaultMaxLoginAttemptsPerIP
	}
	if window <= 0 {
		window = DefaultLoginRateLimitWindow
	}

	now := s.clock().UTC()
	since := now.Add(-window)

	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// Deterministic lock order prevents deadlocks across concurrent logins.
	if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended($1::text, 0))`, "valufi-admin-rl-ip:"+ip); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended($1::text, 0))`, "valufi-admin-rl-email:"+normEmail); err != nil {
		return err
	}

	var ipCount int64
	if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM admin_login_attempts WHERE client_ip = $1 AND attempted_at > $2`, ip, since).Scan(&ipCount); err != nil {
		return err
	}
	if ipCount >= int64(maxPerIP) {
		return ErrRateLimited
	}

	var emailCount int64
	if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM admin_login_attempts WHERE email_normalized = $1 AND attempted_at > $2`, normEmail, since).Scan(&emailCount); err != nil {
		return err
	}
	if emailCount >= int64(maxPerAccount) {
		return ErrRateLimited
	}

	if _, err := tx.Exec(ctx, `INSERT INTO admin_login_attempts (email_normalized, client_ip, attempted_at) VALUES ($1, $2, $3)`, normEmail, ip, now); err != nil {
		return err
	}
	return tx.Commit(ctx)
}
