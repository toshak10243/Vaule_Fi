-- name: GetAdminUserByEmail :one
SELECT *
FROM admin_users
WHERE email = $1;

-- name: CreateAdminUser :one
INSERT INTO admin_users (email, display_name, password_hash, role, status, mfa_required)
VALUES ($1, $2, $3, $4, 'active', TRUE)
RETURNING *;

-- name: GetAdminUserByID :one
SELECT *
FROM admin_users
WHERE id = $1;

-- name: CreateAdminSession :one
INSERT INTO admin_sessions (
    admin_user_id,
    token_digest,
    mfa_verified_at,
    expires_at
) VALUES (
    $1, $2, $3, $4
)
RETURNING *;

-- name: GetActiveAdminSessionByDigest :one
SELECT s.*, u.role, u.status, u.mfa_required
FROM admin_sessions s
JOIN admin_users u ON u.id = s.admin_user_id
WHERE s.token_digest = $1
  AND s.revoked_at IS NULL
  AND s.expires_at > $2
  AND u.status = 'active';

-- name: RevokeAdminSession :exec
UPDATE admin_sessions
SET revoked_at = $2
WHERE id = $1
  AND revoked_at IS NULL;

-- name: InsertAdminAuditEvent :exec
INSERT INTO admin_audit_events (
    admin_user_id,
    action,
    outcome,
    request_id
) VALUES (
    $1, $2, $3, $4
);

-- name: UpsertPendingTOTPCredential :one
INSERT INTO admin_totp_credentials (admin_user_id, encrypted_secret, confirmed_at, last_accepted_step, updated_at)
VALUES ($1, $2, NULL, 0, $3)
ON CONFLICT (admin_user_id) DO UPDATE
SET encrypted_secret = EXCLUDED.encrypted_secret,
    confirmed_at = NULL,
    last_accepted_step = 0,
    updated_at = EXCLUDED.updated_at
RETURNING *;

-- name: GetTOTPCredentialForUpdate :one
SELECT *
FROM admin_totp_credentials
WHERE admin_user_id = $1
FOR UPDATE;

-- name: ConfirmTOTPCredential :one
UPDATE admin_totp_credentials
SET confirmed_at = $2,
    last_accepted_step = $3,
    updated_at = $2
WHERE admin_user_id = $1
  AND confirmed_at IS NULL
RETURNING *;

-- name: AcceptTOTPStep :one
UPDATE admin_totp_credentials
SET last_accepted_step = $2,
    updated_at = $3
WHERE admin_user_id = $1
  AND confirmed_at IS NOT NULL
  AND last_accepted_step < $2
RETURNING *;

-- name: CreateAdminAuthTransaction :one
INSERT INTO admin_auth_transactions (admin_user_id, primary_verified_at, expires_at)
VALUES ($1, $2, $3)
RETURNING *;

-- name: GetAdminAuthTransactionForUpdate :one
SELECT *
FROM admin_auth_transactions
WHERE id = $1
FOR UPDATE;

-- name: IncrementAdminAuthTxAttempts :one
UPDATE admin_auth_transactions
SET attempts = attempts + 1
WHERE id = $1
RETURNING *;

-- name: ConsumeAdminAuthTransaction :one
UPDATE admin_auth_transactions
SET consumed_at = $2
WHERE id = $1
  AND consumed_at IS NULL
  AND expires_at > $2
  AND attempts < max_attempts
RETURNING *;
