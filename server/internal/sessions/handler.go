package sessions

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
)

const maxSessionBodyBytes int64 = 16 << 10

type refreshRequest struct {
	RefreshToken string `json:"refresh_token"`
}

type Handler struct {
	service *Service
}

func NewHandler(service *Service) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(apiV1 *gin.RouterGroup, authMW gin.HandlerFunc) {
	apiV1.POST("/auth/session/refresh", h.Refresh)

	protected := apiV1.Group("")
	protected.Use(authMW)
	protected.POST("/auth/logout", h.Logout)
	protected.GET("/me/devices", h.ListDevices)
	protected.DELETE("/me/devices/:id", h.RevokeDevice)
	protected.GET("/me/sessions", h.ListSessions)
	protected.DELETE("/me/sessions/:id", h.RevokeSession)
	protected.POST("/me/sessions/revoke-all", h.RevokeAll)
}

func (h *Handler) Refresh(c *gin.Context) {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxSessionBodyBytes)
	var req refreshRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}

	pair, err := h.service.Refresh(c.Request.Context(), req.RefreshToken)
	if err != nil {
		if errors.Is(err, ErrSessionInvalid) || errors.Is(err, ErrSessionRevoked) {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired refresh token.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}

	httpx.OK(c, http.StatusOK, pair)
}

func (h *Handler) Logout(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	if err := h.service.Logout(c.Request.Context(), p.UserID, p.SessionID); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, gin.H{"revoked": true})
}

func (h *Handler) RevokeAll(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	if err := h.service.RevokeAll(c.Request.Context(), p.UserID); err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, gin.H{"revoked_all": true})
}

func (h *Handler) ListDevices(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	devices, err := h.service.ListDevices(c.Request.Context(), p.UserID)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, devices)
}

func (h *Handler) RevokeDevice(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	dev, err := h.service.RevokeDevice(c.Request.Context(), p.UserID, c.Param("id"))
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "Device not found.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, dev)
}

func (h *Handler) ListSessions(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	list, err := h.service.ListSessions(c.Request.Context(), p.UserID)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, list)
}

func (h *Handler) RevokeSession(c *gin.Context) {
	p, ok := middleware.GetPrincipal(c)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
		return
	}
	sess, err := h.service.RevokeSession(c.Request.Context(), p.UserID, c.Param("id"))
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "Session not found.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
		return
	}
	httpx.OK(c, http.StatusOK, sess)
}
