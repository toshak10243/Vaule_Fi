-- name: GetServiceMetadata :one
SELECT key, value, updated_at
FROM service_metadata
WHERE key = $1;

-- name: UpsertServiceMetadata :one
INSERT INTO service_metadata (key, value, updated_at)
VALUES ($1, $2, NOW())
ON CONFLICT (key) DO UPDATE
SET value = EXCLUDED.value,
    updated_at = NOW()
RETURNING key, value, updated_at;

-- name: DeleteServiceMetadata :exec
DELETE FROM service_metadata
WHERE key = $1;
