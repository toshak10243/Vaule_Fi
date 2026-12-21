package sessions

import (
	"context"
	"errors"
	"strings"
	"time"

	"valufi/server/internal/middleware"
	"valufi/server/internal/users"
)

var (
	ErrInvalidInput   = errors.New("invalid session or device input")
	ErrSessionInvalid = errors.New("session is invalid or expired")
	ErrSessionRevoked = errors.New("session has been revoked")
	ErrNotFound       = errors.New("resource not found")
	ErrStore          = errors.New("session store error")
)

type Policy struct {
	RefreshTTL time.Duration
	IdleTTL    time.Duration
}

func DefaultPolicy() Policy {
	return Policy{
		RefreshTTL: 30 * 24 * time.Hour,
		IdleTTL:    7 * 24 * time.Hour,
	}
}

type TokenPair struct {
	AccessToken      string    `json:"access_token"`
	AccessExpiresAt  time.Time `json:"access_expires_at"`
	RefreshToken     string    `json:"refresh_token"`
	RefreshExpiresAt time.Time `json:"refresh_expires_at"`
	SessionID        string    `json:"session_id"`
	DeviceID         string    `json:"device_id"`
}

type Service struct {
	store  Store
	tokens *TokenManager
	policy Policy
	clock  func() time.Time
	newID  func() (string, error)
}

func NewService(store Store, tokens *TokenManager, policy Policy, clock func() time.Time, newID func() (string, error)) *Service {
	if policy.RefreshTTL <= 0 {
		policy.RefreshTTL = DefaultPolicy().RefreshTTL
	}
	if policy.IdleTTL <= 0 {
		policy.IdleTTL = DefaultPolicy().IdleTTL
	}
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	if newID == nil {
		newID = users.NewUUIDv4
	}
	return &Service{
		store:  store,
		tokens: tokens,
		policy: policy,
		clock:  clock,
		newID:  newID,
	}
}

// ValidateAccessToken implements middleware.AccessTokenValidator.
func (s *Service) ValidateAccessToken(rawToken string) (middleware.Principal, error) {
	claims, err := s.tokens.VerifyAccessToken(rawToken)
	if err != nil {
		return middleware.Principal{}, err
	}
	return middleware.Principal{
		UserID:    claims.Subject,
		SessionID: claims.SessionID,
		DeviceID:  claims.DeviceID,
	}, nil
}

// IssueSession enrolls/updates the device and creates a new opaque refresh-token family
// plus a short-lived HS256 access token. Only active accounts may receive sessions.
func (s *Service) IssueSession(ctx context.Context, userID, installID, label, platform string) (TokenPair, error) {
	now := s.clock().UTC()
	installID = strings.TrimSpace(installID)
	if userID == "" || installID == "" || len(installID) > 128 {
		return TokenPair{}, ErrInvalidInput
	}

	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return TokenPair{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	status, err := tx.GetUserStatus(ctx, userID)
	if err != nil || status != string(users.StatusActive) {
		return TokenPair{}, ErrSessionInvalid
	}

	deviceID, err := s.newID()
	if err != nil {
		return TokenPair{}, ErrStore
	}
	device, err := tx.UpsertDevice(ctx, deviceID, userID, installID, strings.TrimSpace(label), strings.TrimSpace(platform), now)
	if err != nil {
		return TokenPair{}, err
	}
	if device.RevokedAt != nil {
		return TokenPair{}, ErrSessionRevoked
	}

	sessionID, err := s.newID()
	if err != nil {
		return TokenPair{}, ErrStore
	}
	familyID, err := s.newID()
	if err != nil {
		return TokenPair{}, ErrStore
	}
	rawRefresh, digest, err := GenerateOpaqueRefreshToken()
	if err != nil {
		return TokenPair{}, ErrStore
	}

	expiresAt := now.Add(s.policy.RefreshTTL)
	idleExpiresAt := now.Add(s.policy.IdleTTL)
	if idleExpiresAt.After(expiresAt) {
		idleExpiresAt = expiresAt
	}

	if _, err := tx.CreateSession(ctx, RefreshSession{
		ID:            sessionID,
		UserID:        userID,
		DeviceID:      device.ID,
		TokenDigest:   digest,
		FamilyID:      familyID,
		ExpiresAt:     expiresAt,
		IdleExpiresAt: idleExpiresAt,
		CreatedAt:     now,
	}); err != nil {
		return TokenPair{}, err
	}

	if err := tx.Commit(ctx); err != nil {
		return TokenPair{}, err
	}

	accessToken, accessExp, err := s.tokens.IssueAccessToken(userID, sessionID, device.ID)
	if err != nil {
		return TokenPair{}, ErrStore
	}

	return TokenPair{
		AccessToken:      accessToken,
		AccessExpiresAt:  accessExp,
		RefreshToken:     rawRefresh,
		RefreshExpiresAt: expiresAt,
		SessionID:        sessionID,
		DeviceID:         device.ID,
	}, nil
}

// Refresh rotates an opaque refresh token atomically under a PostgreSQL FOR UPDATE lock.
// If a previously rotated or revoked token is replayed, the ENTIRE session family is revoked
// immediately and committed before returning ErrSessionRevoked.
func (s *Service) Refresh(ctx context.Context, rawRefreshToken string) (TokenPair, error) {
	rawRefreshToken = strings.TrimSpace(rawRefreshToken)
	if rawRefreshToken == "" {
		return TokenPair{}, ErrSessionInvalid
	}

	now := s.clock().UTC()
	digest := HashRefreshToken(rawRefreshToken)

	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return TokenPair{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	current, err := tx.GetSessionByDigestForUpdate(ctx, digest)
	if err != nil {
		return TokenPair{}, ErrSessionInvalid
	}

	// Token reuse or revoked-session replay: revoke the entire family atomically!
	if current.RotatedAt != nil || current.RevokedAt != nil {
		_ = tx.RevokeFamily(ctx, current.FamilyID, now)
		_ = tx.Commit(ctx)
		return TokenPair{}, ErrSessionRevoked
	}

	if !current.ExpiresAt.After(now) || !current.IdleExpiresAt.After(now) {
		return TokenPair{}, ErrSessionInvalid
	}

	status, err := tx.GetUserStatus(ctx, current.UserID)
	if err != nil || status != string(users.StatusActive) {
		_ = tx.RevokeFamily(ctx, current.FamilyID, now)
		_ = tx.Commit(ctx)
		return TokenPair{}, ErrSessionRevoked
	}

	newSessionID, err := s.newID()
	if err != nil {
		return TokenPair{}, ErrStore
	}
	newRawRefresh, newDigest, err := GenerateOpaqueRefreshToken()
	if err != nil {
		return TokenPair{}, ErrStore
	}

	idleExpiresAt := now.Add(s.policy.IdleTTL)
	if idleExpiresAt.After(current.ExpiresAt) {
		idleExpiresAt = current.ExpiresAt
	}

	if _, err := tx.CreateSession(ctx, RefreshSession{
		ID:            newSessionID,
		UserID:        current.UserID,
		DeviceID:      current.DeviceID,
		TokenDigest:   newDigest,
		FamilyID:      current.FamilyID,
		ExpiresAt:     current.ExpiresAt,
		IdleExpiresAt: idleExpiresAt,
		CreatedAt:     now,
	}); err != nil {
		return TokenPair{}, err
	}
	if err := tx.MarkSessionRotated(ctx, current.ID, newSessionID, now); err != nil {
		return TokenPair{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return TokenPair{}, err
	}

	accessToken, accessExp, err := s.tokens.IssueAccessToken(current.UserID, newSessionID, current.DeviceID)
	if err != nil {
		return TokenPair{}, ErrStore
	}

	return TokenPair{
		AccessToken:      accessToken,
		AccessExpiresAt:  accessExp,
		RefreshToken:     newRawRefresh,
		RefreshExpiresAt: current.ExpiresAt,
		SessionID:        newSessionID,
		DeviceID:         current.DeviceID,
	}, nil
}

func (s *Service) Logout(ctx context.Context, userID, sessionID string) error {
	_, err := s.RevokeSession(ctx, userID, sessionID)
	if errors.Is(err, ErrNotFound) {
		return nil
	}
	return err
}

func (s *Service) RevokeAll(ctx context.Context, userID string) error {
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := tx.RevokeAllForUser(ctx, userID, s.clock().UTC()); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (s *Service) ListDevices(ctx context.Context, userID string) ([]Device, error) {
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	return tx.ListDevices(ctx, userID)
}

func (s *Service) RevokeDevice(ctx context.Context, userID, deviceID string) (Device, error) {
	now := s.clock().UTC()
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return Device{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	dev, err := tx.RevokeDevice(ctx, deviceID, userID, now)
	if err != nil {
		return Device{}, err
	}
	if err := tx.RevokeSessionsByDevice(ctx, deviceID, userID, now); err != nil {
		return Device{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return Device{}, err
	}
	return dev, nil
}

func (s *Service) ListSessions(ctx context.Context, userID string) ([]RefreshSession, error) {
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	return tx.ListActiveSessions(ctx, userID, s.clock().UTC())
}

func (s *Service) RevokeSession(ctx context.Context, userID, sessionID string) (RefreshSession, error) {
	tx, err := s.store.BeginTx(ctx)
	if err != nil {
		return RefreshSession{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	sess, err := tx.RevokeSession(ctx, sessionID, userID, s.clock().UTC())
	if err != nil {
		return RefreshSession{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return RefreshSession{}, err
	}
	return sess, nil
}
