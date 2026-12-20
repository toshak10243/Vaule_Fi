-- +goose Up
-- P1 Module A: Minimal passwordless identity foundation.
-- Stores ONLY identity lifecycle metadata. NO financial data, NO local PINs,
-- NO passwords, NO optional profile fields, and NO encryption keys.
CREATE TABLE IF NOT EXISTS users (
    id                UUID PRIMARY KEY,
    email_normalized  TEXT NOT NULL UNIQUE,
    email_verified_at TIMESTAMPTZ,
    name              TEXT NOT NULL,
    status            TEXT NOT NULL DEFAULT 'pending_verification',
    last_login_at     TIMESTAMPTZ,
    deleted_at        TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT users_email_nonempty CHECK (length(trim(email_normalized)) > 0),
    CONSTRAINT users_email_lowercase CHECK (email_normalized = lower(email_normalized)),
    CONSTRAINT users_name_nonempty CHECK (length(trim(name)) > 0 AND length(name) <= 120),
    CONSTRAINT users_status_valid CHECK (
        status IN ('pending_verification', 'active', 'disabled', 'deletion_pending')
    ),
    CONSTRAINT users_active_requires_verified_email CHECK (
        status <> 'active' OR email_verified_at IS NOT NULL
    )
);

CREATE INDEX IF NOT EXISTS idx_users_status ON users (status);
CREATE INDEX IF NOT EXISTS idx_users_created_at ON users (created_at);

-- +goose Down
DROP TABLE IF EXISTS users;
