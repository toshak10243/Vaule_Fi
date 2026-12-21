-- +goose Up
-- P1 Track A (WebAuthn): Short-lived single-use ceremony challenges and initial enrollment authorizations.
-- Never stores private keys, raw biometric templates, or plaintext bearer tokens.

CREATE TABLE webauthn_challenges (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID REFERENCES users (id) ON DELETE CASCADE,
    ceremony        TEXT NOT NULL CHECK (ceremony IN ('registration', 'authentication')),
    challenge_b64   TEXT NOT NULL UNIQUE CHECK (char_length(challenge_b64) BETWEEN 16 AND 256),
    session_json    JSONB NOT NULL,
    expires_at      TIMESTAMPTZ NOT NULL,
    consumed_at     TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT webauthn_challenges_registration_has_user
        CHECK (ceremony <> 'registration' OR user_id IS NOT NULL)
);

CREATE INDEX idx_webauthn_challenges_user_ceremony
    ON webauthn_challenges (user_id, ceremony, expires_at)
    WHERE consumed_at IS NULL;

CREATE INDEX idx_webauthn_challenges_expires_at
    ON webauthn_challenges (expires_at);

-- Purpose-bound, account-bound, short-lived, single-use authorization token
-- issued only after verified email ownership for initial passkey enrollment.
-- Only the SHA-256 hex digest of the token is persisted.
CREATE TABLE passkey_enrollment_authorizations (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    purpose         TEXT NOT NULL CHECK (purpose IN ('initial_passkey_enrollment', 'additional_passkey_enrollment')),
    token_digest    TEXT NOT NULL UNIQUE CHECK (token_digest ~ '^[0-9a-f]{64}$'),
    expires_at      TIMESTAMPTZ NOT NULL,
    consumed_at     TIMESTAMPTZ,
    revoked_at      TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_enrollment_auth_user_active
    ON passkey_enrollment_authorizations (user_id, purpose, expires_at)
    WHERE consumed_at IS NULL AND revoked_at IS NULL;

-- +goose Down
DROP TABLE IF EXISTS passkey_enrollment_authorizations;
DROP TABLE IF EXISTS webauthn_challenges;
