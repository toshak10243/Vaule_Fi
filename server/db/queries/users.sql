-- name: CreatePendingUser :one
INSERT INTO users (
    id,
    email_normalized,
    name,
    status,
    created_at,
    updated_at
)
VALUES (
    $1,
    $2,
    $3,
    'pending_verification',
    $4,
    $4
)
RETURNING id, email_normalized, email_verified_at, name, status, last_login_at, deleted_at, created_at, updated_at;

-- name: GetUserByID :one
SELECT id, email_normalized, email_verified_at, name, status, last_login_at, deleted_at, created_at, updated_at
FROM users
WHERE id = $1;

-- name: GetUserByEmailNormalized :one
SELECT id, email_normalized, email_verified_at, name, status, last_login_at, deleted_at, created_at, updated_at
FROM users
WHERE email_normalized = $1;

-- name: ActivatePendingUser :one
UPDATE users
SET status = 'active',
    email_verified_at = $2,
    updated_at = $2
WHERE id = $1
  AND status = 'pending_verification'
RETURNING id, email_normalized, email_verified_at, name, status, last_login_at, deleted_at, created_at, updated_at;
