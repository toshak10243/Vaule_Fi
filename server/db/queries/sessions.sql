-- name: UpsertUserDevice :one
INSERT INTO user_devices (
    id, user_id, install_id, device_label, platform, enrolled_at, last_seen_at
)
VALUES (
    $1, $2, $3, $4, $5, $6, $6
)
ON CONFLICT (user_id, install_id) DO UPDATE
SET device_label = CASE WHEN EXCLUDED.device_label <> '' THEN EXCLUDED.device_label ELSE user_devices.device_label END,
    platform     = CASE WHEN EXCLUDED.platform <> '' THEN EXCLUDED.platform ELSE user_devices.platform END,
    last_seen_at = EXCLUDED.last_seen_at
RETURNING id, user_id, install_id, device_label, platform, enrolled_at, last_seen_at, revoked_at;

-- name: ListUserDevices :many
SELECT id, user_id, install_id, device_label, platform, enrolled_at, last_seen_at, revoked_at
FROM user_devices
WHERE user_id = $1
ORDER BY last_seen_at DESC;

-- name: RevokeUserDevice :one
UPDATE user_devices
SET revoked_at = $3
WHERE id = $1
  AND user_id = $2
  AND revoked_at IS NULL
RETURNING id, user_id, install_id, device_label, platform, enrolled_at, last_seen_at, revoked_at;

-- name: CreateRefreshSession :one
INSERT INTO refresh_sessions (
    id, user_id, device_id, token_digest, family_id, expires_at, idle_expires_at, created_at
)
VALUES (
    $1, $2, $3, $4, $5, $6, $7, $8
)
RETURNING id, user_id, device_id, token_digest, family_id, expires_at, idle_expires_at, rotated_at, revoked_at, replaced_by, created_at;

-- name: GetRefreshSessionByDigestForUpdate :one
SELECT id, user_id, device_id, token_digest, family_id, expires_at, idle_expires_at, rotated_at, revoked_at, replaced_by, created_at
FROM refresh_sessions
WHERE token_digest = $1
FOR UPDATE;

-- name: MarkRefreshSessionRotated :exec
UPDATE refresh_sessions
SET rotated_at = $2,
    replaced_by = $3
WHERE id = $1
  AND rotated_at IS NULL
  AND revoked_at IS NULL;

-- name: RevokeRefreshSessionFamily :exec
UPDATE refresh_sessions
SET revoked_at = $2
WHERE family_id = $1
  AND revoked_at IS NULL;

-- name: RevokeAllUserSessions :exec
UPDATE refresh_sessions
SET revoked_at = $2
WHERE user_id = $1
  AND revoked_at IS NULL;

-- name: RevokeSessionsByDevice :exec
UPDATE refresh_sessions
SET revoked_at = $3
WHERE device_id = $1
  AND user_id = $2
  AND revoked_at IS NULL;

-- name: RevokeUserSession :one
UPDATE refresh_sessions
SET revoked_at = $3
WHERE id = $1
  AND user_id = $2
  AND revoked_at IS NULL
RETURNING id, user_id, device_id, token_digest, family_id, expires_at, idle_expires_at, rotated_at, revoked_at, replaced_by, created_at;

-- name: ListActiveUserSessions :many
SELECT id, user_id, device_id, token_digest, family_id, expires_at, idle_expires_at, rotated_at, revoked_at, replaced_by, created_at
FROM refresh_sessions
WHERE user_id = $1
  AND rotated_at IS NULL
  AND revoked_at IS NULL
  AND expires_at > $2
ORDER BY created_at DESC;
