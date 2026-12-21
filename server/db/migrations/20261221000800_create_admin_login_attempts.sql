-- +goose Up
-- P1 Track B: Isolated PostgreSQL-backed admin login rate limiting.
-- Completely separate from consumer OTP rate limiting tables.
-- Never stores plaintext passwords or credentials.

CREATE TABLE admin_login_attempts (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email_normalized TEXT NOT NULL,
    client_ip        TEXT NOT NULL,
    attempted_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_admin_login_attempts_email_time
    ON admin_login_attempts (email_normalized, attempted_at DESC);

CREATE INDEX idx_admin_login_attempts_ip_time
    ON admin_login_attempts (client_ip, attempted_at DESC);

-- +goose Down
DROP TABLE IF EXISTS admin_login_attempts;
