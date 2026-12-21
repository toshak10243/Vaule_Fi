-- name: CreateWebAuthnChallenge :one
INSERT INTO webauthn_challenges (
    user_id,
    ceremony,
    challenge_b64,
    session_json,
    expires_at
) VALUES (
    $1, $2, $3, $4, $5
)
RETURNING *;

-- name: GetWebAuthnChallengeForUpdate :one
SELECT *
FROM webauthn_challenges
WHERE challenge_b64 = $1
  AND ceremony = $2
FOR UPDATE;

-- name: ConsumeWebAuthnChallenge :one
UPDATE webauthn_challenges
SET consumed_at = $2
WHERE id = $1
  AND consumed_at IS NULL
  AND expires_at > $2
RETURNING *;

-- name: CreateEnrollmentAuthorization :one
INSERT INTO passkey_enrollment_authorizations (
    user_id,
    purpose,
    token_digest,
    expires_at
) VALUES (
    $1, $2, $3, $4
)
RETURNING *;

-- name: GetEnrollmentAuthorizationForUpdate :one
SELECT *
FROM passkey_enrollment_authorizations
WHERE token_digest = $1
  AND purpose = $2
FOR UPDATE;

-- name: ConsumeEnrollmentAuthorization :one
UPDATE passkey_enrollment_authorizations
SET consumed_at = $2
WHERE id = $1
  AND consumed_at IS NULL
  AND revoked_at IS NULL
  AND expires_at > $2
RETURNING *;

-- name: RevokeUserEnrollmentAuthorizations :exec
UPDATE passkey_enrollment_authorizations
SET revoked_at = $2
WHERE user_id = $1
  AND purpose = $3
  AND consumed_at IS NULL
  AND revoked_at IS NULL;

-- name: CreatePasskeyCredential :one
INSERT INTO passkey_credentials (
    id,
    user_id,
    device_id,
    credential_id,
    public_key,
    sign_count,
    transports
) VALUES (
    $1, $2, $3, $4, $5, $6, $7
)
RETURNING *;

-- name: GetPasskeyCredentialByID :one
SELECT *
FROM passkey_credentials
WHERE credential_id = $1
  AND revoked_at IS NULL;

-- name: ListActivePasskeyCredentialsByUser :many
SELECT *
FROM passkey_credentials
WHERE user_id = $1
  AND revoked_at IS NULL
ORDER BY created_at DESC;

-- name: UpdatePasskeySignCount :one
UPDATE passkey_credentials
SET sign_count = $2,
    last_used_at = $3
WHERE id = $1
  AND revoked_at IS NULL
RETURNING *;

-- name: RevokePasskeyCredential :one
UPDATE passkey_credentials
SET revoked_at = $3
WHERE id = $1
  AND user_id = $2
  AND revoked_at IS NULL
RETURNING *;
