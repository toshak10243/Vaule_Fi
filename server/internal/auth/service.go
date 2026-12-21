package auth

import (
	"context"
	"errors"
	"strings"
	"time"

	"valufi/server/internal/email"
	"valufi/server/internal/otp"
	"valufi/server/internal/users"
)

var (
	ErrChallengeInvalid    = errors.New("verification challenge is invalid or expired")
	ErrInvalidCode         = errors.New("verification code is invalid")
	ErrMaxAttemptsExceeded = errors.New("maximum verification attempts exceeded")
	ErrRateLimited         = errors.New("too many verification requests")
	ErrEmailDelivery       = errors.New("unable to deliver verification email")
	ErrStore               = errors.New("verification store error")
)

// Policy defines configurable OTP expiry, cooldown, attempt, and rate-limit bounds.
type Policy struct {
	Expiry                  time.Duration
	ResendCooldown          time.Duration
	MaxAttempts             int
	MaxChallengesPerEmailHr int
	MaxChallengesPerIPHr    int
	EmailSendTimeout        time.Duration
}

// DefaultPolicy returns conservative P1 defaults documented in docs/02_ARCHITECTURE_SECURITY.md [A-04].
func DefaultPolicy() Policy {
	return Policy{
		Expiry:                  5 * time.Minute,
		ResendCooldown:          60 * time.Second,
		MaxAttempts:             5,
		MaxChallengesPerEmailHr: 5,
		MaxChallengesPerIPHr:    20,
		EmailSendTimeout:        5 * time.Second,
	}
}

// StartResult returns generic non-enumerating metadata after starting or resending verification.
type StartResult struct {
	ChallengeID        string `json:"challenge_id"`
	ExpiresInSeconds   int    `json:"expires_in_seconds"`
	ResendAfterSeconds int    `json:"resend_after_seconds"`
}

// VerifyResult confirms email ownership verification without issuing session tokens.
// EnrollmentToken is populated only when WebAuthn passkey enrollment is configured.
type VerifyResult struct {
	UserID          string `json:"user_id"`
	Verified        bool   `json:"verified"`
	Status          string `json:"status"`
	EnrollmentToken string `json:"enrollment_token,omitempty"`
}

// EnrollmentIssuer generates a short-lived, single-use passkey enrollment token
// and persists its digest using the caller's active PostgreSQL transaction.
type EnrollmentIssuer func(ctx context.Context, tx Tx, userID string, now time.Time) (string, error)

// SignupService coordinates passwordless registration with HMAC-protected email OTP challenges.
type SignupService struct {
	usersSvc         *users.RegistrationService
	store            Store
	otpGen           *otp.Generator
	sender           email.Sender
	policy           Policy
	clock            func() time.Time
	newID            func() (string, error)
	enrollmentIssuer EnrollmentIssuer
}

// SetEnrollmentIssuer attaches an optional passkey enrollment authorization issuer.
func (s *SignupService) SetEnrollmentIssuer(issuer EnrollmentIssuer) {
	s.enrollmentIssuer = issuer
}

func NewSignupService(
	usersSvc *users.RegistrationService,
	store Store,
	otpGen *otp.Generator,
	sender email.Sender,
	policy Policy,
	clock func() time.Time,
	newID func() (string, error),
) *SignupService {
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	if newID == nil {
		newID = users.NewUUIDv4
	}
	return &SignupService{
		usersSvc: usersSvc,
		store:    store,
		otpGen:   otpGen,
		sender:   sender,
		policy:   policy,
		clock:    clock,
		newID:    newID,
	}
}

// StartSignup creates/reuses a pending user, enforces persistent cooldown and rate limits,
// persists a keyed-HMAC verification challenge, and sends the transient OTP via EmailSender.
//
// Returns a generic accepted response even when an account is already active so callers
// cannot enumerate registered email addresses.
func (s *SignupService) StartSignup(ctx context.Context, input users.RegisterInput, clientIP string) (StartResult, error) {
	now := s.clock().UTC()
	ip := sanitizeIP(clientIP)

	res, err := s.usersSvc.RegisterPending(ctx, input)
	if err != nil {
		if errors.Is(err, users.ErrEmailAlreadyExists) {
			// Generic non-enumerating response: return synthetic challenge ID and policy windows
			// without sending an email or altering the active account.
			fakeID, idErr := s.newID()
			if idErr != nil {
				return StartResult{}, ErrStore
			}
			return StartResult{
				ChallengeID:        fakeID,
				ExpiresInSeconds:   int(s.policy.Expiry.Seconds()),
				ResendAfterSeconds: int(s.policy.ResendCooldown.Seconds()),
			}, nil
		}
		return StartResult{}, err
	}

	return s.issueChallenge(ctx, res.User, ip, now)
}

// ResendVerification enforces persistent cooldown/rate limits, revokes active prior
// challenges for the same user/purpose, and issues a new challenge.
func (s *SignupService) ResendVerification(ctx context.Context, challengeID, clientIP string) (StartResult, error) {
	now := s.clock().UTC()
	ip := sanitizeIP(clientIP)

	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return StartResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	ch, err := tx.GetChallengeForUpdate(ctx, strings.TrimSpace(challengeID))
	if err != nil {
		return StartResult{}, ErrChallengeInvalid
	}
	if ch.Purpose != otp.PurposeSignupEmailVerification {
		return StartResult{}, ErrChallengeInvalid
	}
	if ch.ConsumedAt != nil {
		return StartResult{}, ErrChallengeInvalid
	}

	user, err := tx.GetUserByID(ctx, ch.UserID)
	if err != nil || user.Status != users.StatusPendingVerification {
		return StartResult{}, ErrChallengeInvalid
	}
	if err := tx.Commit(ctx); err != nil {
		return StartResult{}, ErrStore
	}

	return s.issueChallenge(ctx, user, ip, now)
}

// VerifyEmail atomically checks challenge state, HMAC digest, and attempt counter under
// a PostgreSQL FOR UPDATE lock.
//
// Security invariant: failed attempt increments are committed even when returning
// ErrInvalidCode. Successful consumption and user activation commit atomically.
func (s *SignupService) VerifyEmail(ctx context.Context, challengeID, code string) (VerifyResult, error) {
	now := s.clock().UTC()
	cleanID := strings.TrimSpace(challengeID)
	cleanCode := strings.TrimSpace(code)

	if cleanID == "" || !s.otpGen.IsValidFormat(cleanCode) {
		return VerifyResult{}, ErrChallengeInvalid
	}

	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return VerifyResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	ch, err := tx.GetChallengeForUpdate(ctx, cleanID)
	if err != nil {
		return VerifyResult{}, ErrChallengeInvalid
	}
	if ch.Purpose != otp.PurposeSignupEmailVerification {
		return VerifyResult{}, ErrChallengeInvalid
	}
	if ch.ConsumedAt != nil || ch.RevokedAt != nil {
		return VerifyResult{}, ErrChallengeInvalid
	}
	if !ch.ExpiresAt.After(now) {
		return VerifyResult{}, ErrChallengeInvalid
	}
	if ch.Attempts >= ch.MaxAttempts {
		return VerifyResult{}, ErrMaxAttemptsExceeded
	}

	if !s.otpGen.Verify(ch.CodeDigest, ch.ID, ch.Purpose, ch.RecipientEmailNormalized, cleanCode) {
		attempts, incErr := tx.IncrementAttempts(ctx, ch.ID)
		if incErr != nil {
			if errors.Is(incErr, ErrMaxAttemptsExceeded) {
				return VerifyResult{}, ErrMaxAttemptsExceeded
			}
			return VerifyResult{}, incErr
		}
		// Commit failed-attempt increment even though verification failed.
		if commitErr := tx.Commit(ctx); commitErr != nil {
			return VerifyResult{}, ErrStore
		}
		if attempts >= ch.MaxAttempts {
			return VerifyResult{}, ErrMaxAttemptsExceeded
		}
		return VerifyResult{}, ErrInvalidCode
	}

	if _, err := tx.ConsumeChallenge(ctx, ch.ID, now); err != nil {
		return VerifyResult{}, ErrChallengeInvalid
	}

	activated, err := tx.ActivatePendingUser(ctx, ch.UserID, now)
	if err != nil {
		return VerifyResult{}, ErrChallengeInvalid
	}

	var enrollmentToken string
	if s.enrollmentIssuer != nil {
		tok, issueErr := s.enrollmentIssuer(ctx, tx, activated.ID, now)
		if issueErr != nil {
			// Deferred tx.Rollback(ctx) rolls back BOTH OTP consumption and account activation.
			return VerifyResult{}, ErrStore
		}
		enrollmentToken = tok
	}

	if err := tx.Commit(ctx); err != nil {
		return VerifyResult{}, ErrStore
	}

	return VerifyResult{
		UserID:          activated.ID,
		Verified:        true,
		Status:          string(activated.Status),
		EnrollmentToken: enrollmentToken,
	}, nil
}

func (s *SignupService) issueChallenge(ctx context.Context, user users.User, ip string, now time.Time) (StartResult, error) {
	hourAgo := now.Add(-time.Hour)

	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return StartResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// Acquire transaction-scoped advisory locks in deterministic order so concurrent
	// requests sharing an IP or email cannot bypass persistent rate limits.
	if ip != "" {
		if err := tx.AcquireRateLimitLock(ctx, "valufi-otp-ip:"+ip); err != nil {
			return StartResult{}, err
		}
	}
	if err := tx.AcquireRateLimitLock(ctx, "valufi-otp-email:"+user.EmailNormalized); err != nil {
		return StartResult{}, err
	}

	// Persistent per-recipient hourly rate limit.
	emailCount, err := tx.CountRecentByRecipient(ctx, user.EmailNormalized, otp.PurposeSignupEmailVerification, hourAgo)
	if err != nil {
		return StartResult{}, err
	}
	if emailCount >= int64(s.policy.MaxChallengesPerEmailHr) {
		return StartResult{}, ErrRateLimited
	}

	// Persistent per-IP hourly rate limit.
	if ip != "" {
		ipCount, err := tx.CountRecentByIP(ctx, ip, hourAgo)
		if err != nil {
			return StartResult{}, err
		}
		if ipCount >= int64(s.policy.MaxChallengesPerIPHr) {
			return StartResult{}, ErrRateLimited
		}
	}

	// Persistent resend cooldown.
	latest, err := tx.GetLatestChallengeForUserPurpose(ctx, user.ID, otp.PurposeSignupEmailVerification)
	if err == nil && latest.ResendAfter.After(now) {
		return StartResult{}, ErrRateLimited
	}
	if err != nil && !errors.Is(err, users.ErrNotFound) {
		return StartResult{}, err
	}

	// Revoke all previously active challenges so only the newest is usable.
	if err := tx.RevokeActiveChallenges(ctx, user.ID, otp.PurposeSignupEmailVerification, now); err != nil {
		return StartResult{}, err
	}

	challengeID, err := s.newID()
	if err != nil {
		return StartResult{}, ErrStore
	}
	code, err := s.otpGen.Generate()
	if err != nil {
		return StartResult{}, ErrStore
	}
	digest := s.otpGen.Digest(challengeID, otp.PurposeSignupEmailVerification, user.EmailNormalized, code)

	if _, err := tx.CreateChallenge(ctx, CreateChallengeParams{
		ID:                       challengeID,
		UserID:                   user.ID,
		RecipientEmailNormalized: user.EmailNormalized,
		Purpose:                  otp.PurposeSignupEmailVerification,
		CodeDigest:               digest,
		ExpiresAt:                now.Add(s.policy.Expiry),
		MaxAttempts:              s.policy.MaxAttempts,
		ResendAfter:              now.Add(s.policy.ResendCooldown),
		RequestIP:                ip,
		CreatedAt:                now,
	}); err != nil {
		return StartResult{}, err
	}

	if err := tx.Commit(ctx); err != nil {
		return StartResult{}, ErrStore
	}

	// Deliver OTP outside DB transaction with a strict context timeout.
	sendCtx, cancel := context.WithTimeout(ctx, s.policy.EmailSendTimeout)
	defer cancel()

	if err := s.sender.SendVerificationOTP(sendCtx, email.VerificationEmail{
		To:        user.EmailNormalized,
		Name:      user.Name,
		Code:      code,
		ExpiresIn: s.policy.Expiry,
	}); err != nil {
		// Revoke undelivered challenge so its code can never be guessed, while keeping
		// the row so rate-limit/cooldown counts remain enforced.
		s.revokeBestEffort(ctx, challengeID, now)
		return StartResult{}, ErrEmailDelivery
	}

	return StartResult{
		ChallengeID:        challengeID,
		ExpiresInSeconds:   int(s.policy.Expiry.Seconds()),
		ResendAfterSeconds: int(s.policy.ResendCooldown.Seconds()),
	}, nil
}

func (s *SignupService) revokeBestEffort(ctx context.Context, challengeID string, now time.Time) {
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return
	}
	if err := tx.RevokeChallengeByID(ctx, challengeID, now); err != nil {
		_ = tx.Rollback(ctx)
		return
	}
	_ = tx.Commit(ctx)
}

func sanitizeIP(raw string) string {
	ip := strings.TrimSpace(raw)
	if len(ip) > 64 {
		return ip[:64]
	}
	return ip
}
