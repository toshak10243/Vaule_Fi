-- +goose Up
-- P1 Module D: User profiles, preferences, unique referral codes, and referral attribution.
-- Stores non-financial identity/preference metadata only. No balances, transactions, or rewards.

CREATE TABLE user_profiles (
    user_id          UUID PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    display_name     TEXT NOT NULL DEFAULT '' CHECK (char_length(display_name) <= 100),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE user_preferences (
    user_id             UUID PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    preferred_language  TEXT NOT NULL DEFAULT 'en' CHECK (preferred_language ~ '^[a-z]{2}(-[A-Z]{2})?$'),
    preferred_currency  TEXT NOT NULL DEFAULT 'INR' CHECK (preferred_currency ~ '^[A-Z]{3}$'),
    timezone            TEXT NOT NULL DEFAULT 'Asia/Kolkata' CHECK (char_length(timezone) BETWEEN 1 AND 64),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE referral_codes (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL UNIQUE REFERENCES users (id) ON DELETE CASCADE,
    code        TEXT NOT NULL UNIQUE CHECK (code ~ '^[A-Z2-9]{8,12}$'),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE referral_attributions (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    referrer_user_id  UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    referred_user_id  UUID NOT NULL UNIQUE REFERENCES users (id) ON DELETE CASCADE,
    referral_code_id  UUID NOT NULL REFERENCES referral_codes (id) ON DELETE RESTRICT,
    attributed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT referral_attributions_no_self_referral
        CHECK (referrer_user_id <> referred_user_id)
);

CREATE INDEX idx_referral_attributions_referrer
    ON referral_attributions (referrer_user_id, attributed_at DESC);

-- +goose Down
DROP TABLE IF EXISTS referral_attributions;
DROP TABLE IF EXISTS referral_codes;
DROP TABLE IF EXISTS user_preferences;
DROP TABLE IF EXISTS user_profiles;
