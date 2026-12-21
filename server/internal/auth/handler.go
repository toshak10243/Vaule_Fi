package auth

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
	"valufi/server/internal/users"
)

const maxAuthRequestBodyBytes int64 = 16 << 10 // 16 KiB

type signupStartRequest struct {
	Name  string `json:"name"`
	Email string `json:"email"`
}

type emailResendRequest struct {
	ChallengeID string `json:"challenge_id"`
}

type emailVerifyRequest struct {
	ChallengeID string `json:"challenge_id"`
	Code        string `json:"code"`
}

// Handler exposes API v1 passwordless signup and email verification routes.
// No session/access/refresh tokens are returned in this milestone.
type Handler struct {
	service *SignupService
}

func NewHandler(service *SignupService) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	authGroup := rg.Group("/auth")
	authGroup.POST("/signup/start", h.StartSignup)
	authGroup.POST("/email/resend", h.ResendEmail)
	authGroup.POST("/email/verify", h.VerifyEmail)
}

func (h *Handler) StartSignup(c *gin.Context) {
	var req signupStartRequest
	if !decodeBoundedJSON(c, &req) {
		return
	}

	res, err := h.service.StartSignup(c.Request.Context(), users.RegisterInput{
		Name:  req.Name,
		Email: req.Email,
	}, c.ClientIP())
	if err != nil {
		writeAuthError(c, err)
		return
	}

	httpx.OK(c, http.StatusAccepted, res)
}

func (h *Handler) ResendEmail(c *gin.Context) {
	var req emailResendRequest
	if !decodeBoundedJSON(c, &req) {
		return
	}

	res, err := h.service.ResendVerification(c.Request.Context(), req.ChallengeID, c.ClientIP())
	if err != nil {
		writeAuthError(c, err)
		return
	}

	httpx.OK(c, http.StatusAccepted, res)
}

func (h *Handler) VerifyEmail(c *gin.Context) {
	var req emailVerifyRequest
	if !decodeBoundedJSON(c, &req) {
		return
	}

	res, err := h.service.VerifyEmail(c.Request.Context(), req.ChallengeID, req.Code)
	if err != nil {
		writeAuthError(c, err)
		return
	}

	httpx.OK(c, http.StatusOK, res)
}

func decodeBoundedJSON(c *gin.Context, dst any) bool {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxAuthRequestBodyBytes)
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			httpx.Error(c, http.StatusRequestEntityTooLarge, httpx.CodePayloadTooLarge, "Request payload is too large.")
			return false
		}
		httpx.ValidationError(c, "Check the request body.", nil)
		return false
	}
	return true
}

func writeAuthError(c *gin.Context, err error) {
	var fv *users.FieldValidationError
	if errors.As(err, &fv) {
		httpx.ValidationError(c, "Check the highlighted fields.", fv.Fields)
		return
	}

	switch {
	case errors.Is(err, ErrRateLimited):
		httpx.Error(c, http.StatusTooManyRequests, httpx.CodeTooManyRequests, "Too many requests. Please wait and try again.")
	case errors.Is(err, ErrMaxAttemptsExceeded):
		httpx.Error(c, http.StatusTooManyRequests, httpx.CodeTooManyRequests, "Too many failed verification attempts. Request a new code.")
	case errors.Is(err, ErrInvalidCode):
		httpx.Error(c, http.StatusUnprocessableEntity, httpx.CodeUnprocessable, "The verification code is invalid.")
	case errors.Is(err, ErrChallengeInvalid):
		httpx.Error(c, http.StatusUnprocessableEntity, httpx.CodeUnprocessable, "The verification challenge is invalid or expired.")
	case errors.Is(err, ErrEmailDelivery):
		httpx.Error(c, http.StatusServiceUnavailable, httpx.CodeServiceUnavailable, "Unable to send verification email right now.")
	default:
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
	}
}
