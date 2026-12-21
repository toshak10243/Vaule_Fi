package server

import (
	"log/slog"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/adminauth"
	"valufi/server/internal/auth"
	"valufi/server/internal/config"
	"valufi/server/internal/health"
	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
	"valufi/server/internal/profiles"
	"valufi/server/internal/sessions"
	"valufi/server/internal/webauthn"
)

// NewRouter builds the configured Gin engine with centralized error handling and health routes.
func NewRouter(cfg config.Config, logger *slog.Logger, pinger health.Pinger) *gin.Engine {
	return NewRouterWithModules(cfg, logger, pinger, nil, nil, nil)
}

// NewRouterWithAuth builds the configured Gin engine and optionally mounts API v1 auth routes.
func NewRouterWithAuth(cfg config.Config, logger *slog.Logger, pinger health.Pinger, authHandler *auth.Handler) *gin.Engine {
	return NewRouterWithModules(cfg, logger, pinger, authHandler, nil, nil)
}

// NewRouterWithModules builds the configured Gin engine with optional auth and session modules.
func NewRouterWithModules(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	return NewRouterWithAllModules(cfg, logger, pinger, authHandler, sessionHandler, nil, authMW)
}

// NewRouterWithWebAuthn builds the configured Gin engine with auth, session, and WebAuthn passkey modules.
func NewRouterWithWebAuthn(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	webauthnHandler *webauthn.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	return NewRouterWithAllModulesAndWebAuthn(cfg, logger, pinger, authHandler, sessionHandler, nil, webauthnHandler, authMW)
}

// NewRouterWithAllModules builds the configured Gin engine with auth, session, and profile modules.
func NewRouterWithAllModules(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	profileHandler *profiles.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	return NewRouterWithAllModulesAndWebAuthn(cfg, logger, pinger, authHandler, sessionHandler, profileHandler, nil, authMW)
}

// NewRouterWithAdmin builds the configured Gin engine with optional isolated admin auth routes.
func NewRouterWithAdmin(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	profileHandler *profiles.Handler,
	adminHandler *adminauth.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	return NewRouterWithAll(cfg, logger, pinger, authHandler, sessionHandler, profileHandler, nil, adminHandler, authMW)
}

// NewRouterWithAllModulesAndWebAuthn builds the configured Gin engine with all consumer API v1 modules.
func NewRouterWithAllModulesAndWebAuthn(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	profileHandler *profiles.Handler,
	webauthnHandler *webauthn.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	return NewRouterWithAll(cfg, logger, pinger, authHandler, sessionHandler, profileHandler, webauthnHandler, nil, authMW)
}

// NewRouterWithAll builds the configured Gin engine with all consumer and isolated admin API v1 modules.
func NewRouterWithAll(
	cfg config.Config,
	logger *slog.Logger,
	pinger health.Pinger,
	authHandler *auth.Handler,
	sessionHandler *sessions.Handler,
	profileHandler *profiles.Handler,
	webauthnHandler *webauthn.Handler,
	adminHandler *adminauth.Handler,
	authMW gin.HandlerFunc,
) *gin.Engine {
	gin.SetMode(cfg.GinMode)

	r := gin.New()
	r.HandleMethodNotAllowed = true

	// Do not trust arbitrary proxy headers by default; configure explicitly in production behind Nginx.
	_ = r.SetTrustedProxies(nil)

	r.Use(
		middleware.RequestID(),
		middleware.SecurityHeaders(),
		middleware.SafeLogger(logger),
		middleware.Recovery(logger),
	)

	r.NoRoute(func(c *gin.Context) {
		httpx.Error(c, http.StatusNotFound, httpx.CodeNotFound, "The requested resource was not found.")
	})
	r.NoMethod(func(c *gin.Context) {
		httpx.Error(c, http.StatusMethodNotAllowed, httpx.CodeMethodNotAllowed, "Method not allowed.")
	})

	healthHandler := health.NewHandler(pinger, cfg.DBHealthTimeout)
	healthHandler.RegisterRoutes(r.Group(""))

	apiV1 := r.Group("/api/v1")
	healthHandler.RegisterRoutes(apiV1)
	if authHandler != nil {
		authHandler.RegisterRoutes(apiV1)
	}
	if sessionHandler != nil && authMW != nil {
		sessionHandler.RegisterRoutes(apiV1, authMW)
	}
	if webauthnHandler != nil && authMW != nil {
		webauthnHandler.RegisterRoutes(apiV1, authMW)
	}
	if profileHandler != nil && authMW != nil {
		profileHandler.RegisterRoutes(apiV1, authMW)
	}
	if adminHandler != nil {
		adminHandler.RegisterRoutes(apiV1)
	}

	return r
}
