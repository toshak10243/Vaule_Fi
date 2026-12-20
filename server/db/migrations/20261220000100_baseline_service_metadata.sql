-- +goose Up
-- Minimal P0 schema baseline for migration/sqlc verification.
-- Contains NO authentication, user PII, or financial ledger tables.
CREATE TABLE IF NOT EXISTS service_metadata (
    key         TEXT PRIMARY KEY,
    value       TEXT NOT NULL,
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT service_metadata_key_nonempty CHECK (length(trim(key)) > 0)
);

-- +goose Down
DROP TABLE IF EXISTS service_metadata;
