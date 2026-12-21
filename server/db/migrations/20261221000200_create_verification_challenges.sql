-- +goose Up
-- P1 Module B: Persistent email verification challenges.
-- NEVER stores plaintext OTP codes. code_digest is a keyed HMAC-SHA256 verifier
-- bound to (challenge_id, purpose, recipient_email_normalized, otp).
CREATE TABLE IF NOT EXISTS verification_challenges (
    id                         UUID PRIMARY KEY,
    user_id                    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient_email_normalized TEXT NOT NULL,
    purpose                    TEXT NOT NULL,
    code_digest                TEXT NOT NULL,
    expires_at                 TIMESTAMPTZ NOT NULL,
    attempts                   INTEGER NOT NULL DEFAULT 0,
    max_attempts               INTEGER NOT NULL,
    resend_after               TIMESTAMPTZ NOT NULL,
    consumed_at                TIMESTAMPTZ,
    revoked_at                 TIMESTAMPTZ,
    request_ip                 TEXT NOT NULL DEFAULT '',
    created_at                 TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT vc_purpose_valid CHECK (purpose IN ('signup_email_verification')),
    CONSTRAINT vc_email_nonempty CHECK (length(trim(recipient_email_normalized)) > 0),
    CONSTRAINT vc_email_lowercase CHECK (recipient_email_normalized = lower(recipient_email_normalized)),
    CONSTRAINT vc_digest_nonempty CHECK (length(code_digest) = 64),
    CONSTRAINT vc_attempts_bounds CHECK (attempts >= 0 AND max_attempts >= 1 AND attempts <= max_attempts),
    CONSTRAINT vc_expiry_after_create CHECK (expires_at > created_at),
    CONSTRAINT vc_ip_length CHECK (length(request_ip) <= 64)
);

CREATE INDEX IF NOT EXISTS idx_vc_user_purpose_created
    ON verification_challenges (user_id, purpose, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_vc_recipient_purpose_created
    ON verification_challenges (recipient_email_normalized, purpose, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_vc_request_ip_created
    ON verification_challenges (request_ip, created_at DESC)
    WHERE request_ip <> '';
CREATE INDEX IF NOT EXISTS idx_vc_expires_at
    ON verification_challenges (expires_at);

-- +goose Down
DROP TABLE IF EXISTS verification_challenges;
