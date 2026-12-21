-- name: CreateVerificationChallenge :one
INSERT INTO verification_challenges (
    id,
    user_id,
    recipient_email_normalized,
    purpose,
    code_digest,
    expires_at,
    attempts,
    max_attempts,
    resend_after,
    request_ip,
    created_at
)
VALUES (
    $1, $2, $3, $4, $5, $6, 0, $7, $8, $9, $10
)
RETURNING id, user_id, recipient_email_normalized, purpose, code_digest, expires_at, attempts, max_attempts, resend_after, consumed_at, revoked_at, request_ip, created_at;

-- name: GetVerificationChallengeForUpdate :one
SELECT id, user_id, recipient_email_normalized, purpose, code_digest, expires_at, attempts, max_attempts, resend_after, consumed_at, revoked_at, request_ip, created_at
FROM verification_challenges
WHERE id = $1
FOR UPDATE;

-- name: GetLatestChallengeForUserPurpose :one
SELECT id, user_id, recipient_email_normalized, purpose, code_digest, expires_at, attempts, max_attempts, resend_after, consumed_at, revoked_at, request_ip, created_at
FROM verification_challenges
WHERE user_id = $1
  AND purpose = $2
ORDER BY created_at DESC
LIMIT 1;

-- name: RevokeActiveChallengesForUserPurpose :exec
UPDATE verification_challenges
SET revoked_at = $3
WHERE user_id = $1
  AND purpose = $2
  AND consumed_at IS NULL
  AND revoked_at IS NULL;

-- name: IncrementChallengeAttempts :one
UPDATE verification_challenges
SET attempts = attempts + 1
WHERE id = $1
  AND attempts < max_attempts
RETURNING attempts;

-- name: ConsumeVerificationChallenge :one
UPDATE verification_challenges
SET consumed_at = $2
WHERE id = $1
  AND consumed_at IS NULL
  AND revoked_at IS NULL
  AND expires_at > $2
  AND attempts < max_attempts
RETURNING id, user_id, recipient_email_normalized, purpose, code_digest, expires_at, attempts, max_attempts, resend_after, consumed_at, revoked_at, request_ip, created_at;

-- name: CountRecentChallengesByRecipient :one
SELECT COUNT(*)::bigint
FROM verification_challenges
WHERE recipient_email_normalized = $1
  AND purpose = $2
  AND created_at >= $3;

-- name: CountRecentChallengesByIP :one
SELECT COUNT(*)::bigint
FROM verification_challenges
WHERE request_ip = $1
  AND created_at >= $2;

-- name: AcquireAdvisoryXactLock :exec
SELECT pg_advisory_xact_lock(hashtextextended($1::text, 0));

-- name: RevokeChallengeByID :exec
UPDATE verification_challenges
SET revoked_at = $2
WHERE id = $1
  AND consumed_at IS NULL
  AND revoked_at IS NULL;
