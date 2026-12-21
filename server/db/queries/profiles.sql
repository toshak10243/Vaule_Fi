-- name: UpsertUserProfile :one
INSERT INTO user_profiles (user_id, display_name, updated_at)
VALUES ($1, $2, $3)
ON CONFLICT (user_id) DO UPDATE
SET display_name = EXCLUDED.display_name,
    updated_at = EXCLUDED.updated_at
RETURNING *;

-- name: GetUserProfile :one
SELECT *
FROM user_profiles
WHERE user_id = $1;

-- name: UpsertUserPreferences :one
INSERT INTO user_preferences (user_id, preferred_language, preferred_currency, timezone, updated_at)
VALUES ($1, $2, $3, $4, $5)
ON CONFLICT (user_id) DO UPDATE
SET preferred_language = EXCLUDED.preferred_language,
    preferred_currency = EXCLUDED.preferred_currency,
    timezone = EXCLUDED.timezone,
    updated_at = EXCLUDED.updated_at
RETURNING *;

-- name: GetUserPreferences :one
SELECT *
FROM user_preferences
WHERE user_id = $1;

-- name: CreateReferralCode :one
INSERT INTO referral_codes (user_id, code)
VALUES ($1, $2)
RETURNING *;

-- name: GetReferralCodeByUser :one
SELECT *
FROM referral_codes
WHERE user_id = $1;

-- name: GetActiveReferralCode :one
SELECT *
FROM referral_codes
WHERE code = $1
  AND is_active = TRUE;

-- name: CreateReferralAttribution :one
INSERT INTO referral_attributions (
    referrer_user_id,
    referred_user_id,
    referral_code_id,
    attributed_at
) VALUES (
    $1, $2, $3, $4
)
RETURNING *;

-- name: GetReferralAttributionByReferredUser :one
SELECT *
FROM referral_attributions
WHERE referred_user_id = $1;

-- name: CountReferralsByReferrer :one
SELECT COUNT(*)::BIGINT
FROM referral_attributions
WHERE referrer_user_id = $1;
