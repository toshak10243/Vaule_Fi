package profiles

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
)

const maxProfileBodyBytes int64 = 16 << 10

type updateProfileRequest struct {
	DisplayName string `json:"display_name"`
}

type updatePreferencesRequest struct {
	PreferredLanguage string `json:"preferred_language"`
	PreferredCurrency string `json:"preferred_currency"`
	Timezone          string `json:"timezone"`
}

type attributeReferralRequest struct {
	Code string `json:"code"`
}

type Handler struct {
	service *Service
}

func NewHandler(service *Service) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(apiV1 *gin.RouterGroup, authMW gin.HandlerFunc) {
	me := apiV1.Group("/me")
	me.Use(authMW)
	me.GET("/profile", h.GetProfile)
	me.PATCH("/profile", h.UpdateProfile)
	me.GET("/preferences", h.GetPreferences)
	me.PATCH("/preferences", h.UpdatePreferences)
	me.GET("/referral", h.GetReferral)
	me.POST("/referral/attribute", h.AttributeReferral)
}

func (h *Handler) GetProfile(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	prof, err := h.service.GetProfile(c.Request.Context(), p.UserID)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "Profile not found.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, prof)
}

func (h *Handler) UpdateProfile(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxProfileBodyBytes)
	var req updateProfileRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	prof, err := h.service.UpdateProfile(c.Request.Context(), p.UserID, req.DisplayName)
	if err != nil {
		if errors.Is(err, ErrInvalidDisplayName) {
			httpx.ValidationError(c, "Display name must be at most 100 characters.", nil)
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, prof)
}

func (h *Handler) GetPreferences(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	prefs, err := h.service.GetPreferences(c.Request.Context(), p.UserID)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "Preferences not found.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, prefs)
}

func (h *Handler) UpdatePreferences(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxProfileBodyBytes)
	var req updatePreferencesRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	prefs, err := h.service.UpdatePreferences(c.Request.Context(), p.UserID, req.PreferredLanguage, req.PreferredCurrency, req.Timezone)
	if err != nil {
		if errors.Is(err, ErrInvalidLanguage) || errors.Is(err, ErrInvalidCurrency) || errors.Is(err, ErrInvalidTimezone) {
			httpx.ValidationError(c, "Unsupported language, currency, or timezone.", nil)
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, prefs)
}

func (h *Handler) GetReferral(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	summary, err := h.service.EnsureReferralCode(c.Request.Context(), p.UserID)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, summary)
}

func (h *Handler) AttributeReferral(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxProfileBodyBytes)
	var req attributeReferralRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	if err := h.service.AttributeReferral(c.Request.Context(), p.UserID, req.Code); err != nil {
		switch {
		case errors.Is(err, ErrInvalidReferral):
			httpx.ValidationError(c, "Invalid referral code.", nil)
		case errors.Is(err, ErrSelfReferral):
			httpx.Error(c, http.StatusConflict, httpx.CodeConflict, "Self-referral is not allowed.")
		case errors.Is(err, ErrAlreadyReferred):
			httpx.Error(c, http.StatusConflict, httpx.CodeConflict, "A referral code has already been applied.")
		default:
			httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		}
		return
	}
	httpx.OK(c, http.StatusOK, gin.H{"attributed": true})
}
