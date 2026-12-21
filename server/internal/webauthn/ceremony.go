package webauthn

import (
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	wa "github.com/go-webauthn/webauthn/webauthn"

	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
	"valufi/server/internal/sessions"
)

// Compile-time assertion that Service implements CeremonyService.
var _ CeremonyService = (*Service)(nil)

// Service orchestrates real go-webauthn/webauthn registration & authentication ceremonies,
// atomic challenge/enrollment consumption, and Module C session issuance.
type Service struct {
	engine        *wa.WebAuthn
	store         *PostgresStore
	sessionSvc    *sessions.Service
	challengeTTL  time.Duration
	enrollmentTTL time.Duration
	clock         func() time.Time
}

func NewService(engine *wa.WebAuthn, store *PostgresStore, sessionSvc *sessions.Service, cfg Config, clock func() time.Time) *Service {
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	chTTL := cfg.ChallengeTTL
	if chTTL <= 0 {
		chTTL = DefaultChallengeTTL
	}
	enTTL := cfg.EnrollmentTTL
	if enTTL <= 0 {
		enTTL = DefaultEnrollmentAuthTTL
	}
	return &Service{
		engine:        engine,
		store:         store,
		sessionSvc:    sessionSvc,
		challengeTTL:  chTTL,
		enrollmentTTL: enTTL,
		clock:         clock,
	}
}

type registerBeginRequest struct {
	EnrollmentToken string `json:"enrollment_token"`
}

func (s *Service) BeginRegistration(c *gin.Context) {
	var req registerBeginRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil || req.EnrollmentToken == "" {
		httpx.ValidationError(c, "Valid enrollment_token is required.", nil)
		return
	}

	now := s.clock().UTC()
	userID, err := s.store.ConsumeEnrollmentAuthTx(c.Request.Context(), req.EnrollmentToken, "initial_passkey_enrollment", now)
	if err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired enrollment authorization.")
		return
	}

	user := &UserAdapter{
		ID:          []byte(userID),
		Name:        userID,
		DisplayName: "ValuFi User",
	}
	creation, sessData, err := s.engine.BeginRegistration(user)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not start passkey registration.")
		return
	}
	if err := s.store.SaveChallenge(c.Request.Context(), &userID, "registration", sessData.Challenge, sessData, now.Add(s.challengeTTL)); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not persist registration challenge.")
		return
	}
	httpx.OK(c, http.StatusOK, creation)
}

func (s *Service) FinishRegistration(c *gin.Context) {
	challenge := c.Query("challenge")
	if challenge == "" {
		httpx.ValidationError(c, "Challenge query parameter is required.", nil)
		return
	}

	now := s.clock().UTC()
	rawSess, uid, err := s.store.ConsumeChallengeTx(c.Request.Context(), "registration", challenge, now)
	if err != nil || !uid.Valid {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired registration challenge.")
		return
	}

	var sessData wa.SessionData
	if err := json.Unmarshal(rawSess, &sessData); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not read registration challenge.")
		return
	}

	userID := uid.String()
	user := &UserAdapter{ID: []byte(userID), Name: userID, DisplayName: "ValuFi User"}
	cred, err := s.engine.FinishRegistration(user, sessData, c.Request)
	if err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Passkey registration verification failed.")
		return
	}

	credUUID, err := newUUIDv4()
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not generate credential id.")
		return
	}
	credIDB64 := base64.RawURLEncoding.EncodeToString(cred.ID)
	if err := s.store.SaveCredential(
		c.Request.Context(),
		credUUID,
		userID,
		credIDB64,
		cred.PublicKey,
		int64(cred.Authenticator.SignCount),
		TransportsToStrings(cred.Transport),
	); err != nil {
		httpx.Error(c, http.StatusConflict, httpx.CodeConflict, "Passkey credential could not be stored.")
		return
	}

	httpx.OK(c, http.StatusCreated, gin.H{
		"credential_id": credIDB64,
		"registered":    true,
	})
}

func (s *Service) BeginAuthentication(c *gin.Context) {
	assertion, sessData, err := s.engine.BeginDiscoverableLogin()
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not start passkey login.")
		return
	}
	now := s.clock().UTC()
	if err := s.store.SaveChallenge(c.Request.Context(), nil, "authentication", sessData.Challenge, sessData, now.Add(s.challengeTTL)); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not persist authentication challenge.")
		return
	}
	httpx.OK(c, http.StatusOK, assertion)
}

func (s *Service) FinishAuthentication(c *gin.Context) {
	challenge := c.Query("challenge")
	if challenge == "" {
		httpx.ValidationError(c, "Challenge query parameter is required.", nil)
		return
	}

	now := s.clock().UTC()
	rawSess, _, err := s.store.ConsumeChallengeTx(c.Request.Context(), "authentication", challenge, now)
	if err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired authentication challenge.")
		return
	}

	var sessData wa.SessionData
	if err := json.Unmarshal(rawSess, &sessData); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not read authentication challenge.")
		return
	}

	var resolvedUserID string
	var resolvedCredRowID string
	handler := func(rawID, userHandle []byte) (wa.User, error) {
		credIDB64 := base64.RawURLEncoding.EncodeToString(rawID)
		row, err := s.store.GetActiveCredentialByID(c.Request.Context(), credIDB64)
		if err != nil {
			return nil, err
		}
		if len(userHandle) > 0 && string(userHandle) != row.UserID.String() {
			return nil, ErrInvalidAuth
		}
		resolvedUserID = row.UserID.String()
		resolvedCredRowID = row.ID.String()
		return &UserAdapter{
			ID:          []byte(resolvedUserID),
			Name:        resolvedUserID,
			DisplayName: "ValuFi User",
			Credentials: []wa.Credential{{
				ID:              rawID,
				PublicKey:       row.PublicKey,
				Transport:       StringsToTransports(row.Transports),
				Authenticator:   wa.Authenticator{SignCount: uint32(row.SignCount)},
			}},
		}, nil
	}

	cred, err := s.engine.FinishDiscoverableLogin(handler, sessData, c.Request)
	if err != nil || resolvedUserID == "" {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Passkey authentication failed.")
		return
	}

	_ = s.store.UpdateSignCount(c.Request.Context(), resolvedCredRowID, int64(cred.Authenticator.SignCount), now)

	if s.sessionSvc == nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Session service is not configured.")
		return
	}
	installID := c.GetHeader("X-Device-Install-ID")
	if installID == "" {
		installID = "webauthn-" + resolvedCredRowID[:8]
	}
	pair, err := s.sessionSvc.IssueSession(c.Request.Context(), resolvedUserID, installID, "Passkey Device", "webauthn")
	if err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Could not issue session.")
		return
	}
	httpx.OK(c, http.StatusOK, pair)
}

func (s *Service) ListCredentials(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	creds, err := s.store.ListActiveCredentials(c.Request.Context(), p.UserID)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not list passkey credentials.")
		return
	}
	httpx.OK(c, http.StatusOK, creds)
}

func (s *Service) RevokeCredential(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	if err := s.store.RevokeCredential(c.Request.Context(), c.Param("id"), p.UserID, s.clock().UTC()); err != nil {
		httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "Credential not found.")
		return
	}
	httpx.OK(c, http.StatusOK, gin.H{"revoked": true})
}

// newUUIDv4 generates a random RFC 4122 version 4 UUID string.
func newUUIDv4() (string, error) {
	b, err := randomBytes(16)
	if err != nil {
		return "", err
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}

// Unused helper retained for future test fixture entropy.
func randomBytes(n int) ([]byte, error) {
	b := make([]byte, n)
	_, err := rand.Read(b)
	return b, err
}
