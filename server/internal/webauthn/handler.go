package webauthn

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
)

const maxWebAuthnBodyBytes int64 = 64 << 10

// CeremonyService defines the backend WebAuthn operations exposed by Handler.
type CeremonyService interface {
	BeginRegistration(c *gin.Context)
	FinishRegistration(c *gin.Context)
	BeginAuthentication(c *gin.Context)
	FinishAuthentication(c *gin.Context)
	ListCredentials(c *gin.Context)
	RevokeCredential(c *gin.Context)
}

type Handler struct {
	svc CeremonyService
}

func NewHandler(svc CeremonyService) *Handler {
	return &Handler{svc: svc}
}

// RegisterRoutes mounts the WebAuthn passkey endpoints under /api/v1.
// Credential listing and revocation require an authenticated principal via authMW.
func (h *Handler) RegisterRoutes(apiV1 *gin.RouterGroup, authMW gin.HandlerFunc) {
	passkeys := apiV1.Group("/auth/passkeys")
	passkeys.POST("/register/begin", h.handleBodyLimited(h.svc.BeginRegistration))
	passkeys.POST("/register/finish", h.handleBodyLimited(h.svc.FinishRegistration))
	passkeys.POST("/login/begin", h.handleBodyLimited(h.svc.BeginAuthentication))
	passkeys.POST("/login/finish", h.handleBodyLimited(h.svc.FinishAuthentication))

	me := apiV1.Group("/me/passkeys")
	me.Use(authMW)
	me.GET("", h.requirePrincipal(h.svc.ListCredentials))
	me.DELETE("/:id", h.requirePrincipal(h.svc.RevokeCredential))
}

func (h *Handler) handleBodyLimited(next gin.HandlerFunc) gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxWebAuthnBodyBytes)
		next(c)
	}
}

func (h *Handler) requirePrincipal(next gin.HandlerFunc) gin.HandlerFunc {
	return func(c *gin.Context) {
		if _, ok := middleware.GetPrincipal(c); !ok {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
			return
		}
		next(c)
	}
}
