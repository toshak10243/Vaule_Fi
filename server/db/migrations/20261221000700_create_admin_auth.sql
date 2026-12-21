-- +goose Up
-- P1 Track B: Isolated Administrator Authentication, RBAC, MFA & Audit Log.
-- Completely separated from consumer users, devices, and private financial data.
-- Deny-by-default: no default admin accounts or hardcoded credentials are seeded.

CREATE TABLE admin_users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           TEXT NOT NULL UNIQUE,
    display_name    TEXT NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 100),
    password_hash   TEXT NOT NULL CHECK (password_hash LIKE '$argon2id$%'),
    role            TEXT NOT NULL CHECK (role IN ('super_admin', 'support_admin', 'audit_viewer')),
    status          TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'active', 'disabled')),
    mfa_required    BOOLEAN NOT NULL DEFAULT TRUE,
    mfa_enrolled_at TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE admin_sessions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    admin_user_id   UUID NOT NULL REFERENCES admin_users (id) ON DELETE CASCADE,
    token_digest    TEXT NOT NULL UNIQUE CHECK (token_digest ~ '^[0-9a-f]{64}$'),
    mfa_verified_at TIMESTAMPTZ NOT NULL,
    expires_at      TIMESTAMPTZ NOT NULL,
    revoked_at      TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_admin_sessions_admin_active
    ON admin_sessions (admin_user_id, expires_at)
    WHERE revoked_at IS NULL;

CREATE TABLE admin_audit_events (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    admin_user_id   UUID REFERENCES admin_users (id) ON DELETE SET NULL,
    action          TEXT NOT NULL,
    outcome         TEXT NOT NULL CHECK (outcome IN ('success', 'denied', 'failure')),
    request_id      TEXT NOT NULL DEFAULT '',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_admin_audit_events_created_at
    ON admin_audit_events (created_at DESC);

CREATE TABLE admin_totp_credentials (
    admin_user_id      UUID PRIMARY KEY REFERENCES admin_users (id) ON DELETE CASCADE,
    encrypted_secret   TEXT NOT NULL,
    confirmed_at       TIMESTAMPTZ,
    last_accepted_step BIGINT NOT NULL DEFAULT 0 CHECK (last_accepted_step >= 0),
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE admin_auth_transactions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    admin_user_id       UUID NOT NULL REFERENCES admin_users (id) ON DELETE CASCADE,
    primary_verified_at TIMESTAMPTZ NOT NULL,
    attempts            INT NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    max_attempts        INT NOT NULL DEFAULT 5 CHECK (max_attempts > 0),
    expires_at          TIMESTAMPTZ NOT NULL,
    consumed_at         TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_admin_auth_tx_active
    ON admin_auth_transactions (admin_user_id, expires_at)
    WHERE consumed_at IS NULL;

-- +goose Down
DROP TABLE IF EXISTS admin_auth_transactions;
DROP TABLE IF EXISTS admin_totp_credentials;
DROP TABLE IF EXISTS admin_audit_events;
DROP TABLE IF EXISTS admin_sessions;
DROP TABLE IF EXISTS admin_users;
