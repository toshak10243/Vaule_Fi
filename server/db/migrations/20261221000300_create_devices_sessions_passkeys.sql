-- +goose Up
-- P1 Module C: Devices, passkey credential metadata (public keys only),
-- and opaque rotating refresh sessions.
-- NEVER stores plaintext bearer tokens, private keys, biometrics, or financial data.

CREATE TABLE IF NOT EXISTS user_devices (
    id           UUID PRIMARY KEY,
    user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    install_id   TEXT NOT NULL,
    device_label TEXT NOT NULL DEFAULT '',
    platform     TEXT NOT NULL DEFAULT '',
    enrolled_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    revoked_at   TIMESTAMPTZ,

    CONSTRAINT user_devices_install_nonempty CHECK (length(trim(install_id)) > 0 AND length(install_id) <= 128),
    CONSTRAINT user_devices_label_len CHECK (length(device_label) <= 120),
    CONSTRAINT user_devices_platform_len CHECK (length(platform) <= 32),
    CONSTRAINT user_devices_user_install_unique UNIQUE (user_id, install_id)
);

CREATE INDEX IF NOT EXISTS idx_user_devices_user_id ON user_devices (user_id);

CREATE TABLE IF NOT EXISTS passkey_credentials (
    id            UUID PRIMARY KEY,
    user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id     UUID REFERENCES user_devices(id) ON DELETE SET NULL,
    credential_id TEXT NOT NULL UNIQUE,
    public_key    BYTEA NOT NULL,
    sign_count    BIGINT NOT NULL DEFAULT 0,
    transports    TEXT[] NOT NULL DEFAULT '{}',
    last_used_at  TIMESTAMPTZ,
    revoked_at    TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT passkey_cred_id_nonempty CHECK (length(trim(credential_id)) > 0),
    CONSTRAINT passkey_sign_count_nonneg CHECK (sign_count >= 0)
);

CREATE INDEX IF NOT EXISTS idx_passkey_credentials_user_id ON passkey_credentials (user_id);

CREATE TABLE IF NOT EXISTS refresh_sessions (
    id              UUID PRIMARY KEY,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id       UUID NOT NULL REFERENCES user_devices(id) ON DELETE CASCADE,
    token_digest    TEXT NOT NULL UNIQUE,
    family_id       UUID NOT NULL,
    expires_at      TIMESTAMPTZ NOT NULL,
    idle_expires_at TIMESTAMPTZ NOT NULL,
    rotated_at      TIMESTAMPTZ,
    revoked_at      TIMESTAMPTZ,
    replaced_by     UUID,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT refresh_digest_sha256_hex CHECK (length(token_digest) = 64),
    CONSTRAINT refresh_expiry_after_create CHECK (expires_at > created_at),
    CONSTRAINT refresh_idle_after_create CHECK (idle_expires_at > created_at)
);

CREATE INDEX IF NOT EXISTS idx_refresh_sessions_user_id ON refresh_sessions (user_id);
CREATE INDEX IF NOT EXISTS idx_refresh_sessions_family_id ON refresh_sessions (family_id);
CREATE INDEX IF NOT EXISTS idx_refresh_sessions_device_id ON refresh_sessions (device_id);
CREATE INDEX IF NOT EXISTS idx_refresh_sessions_expires_at ON refresh_sessions (expires_at);

-- +goose Down
DROP TABLE IF EXISTS refresh_sessions;
DROP TABLE IF EXISTS passkey_credentials;
DROP TABLE IF EXISTS user_devices;
