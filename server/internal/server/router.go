package server

import (
	"log/slog"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/auth"
	"valufi/server/internal/config"
	"valufi/server/internal/health"
	"valufi/server/internal/httpx"
	"valufi/server/internal/middleware"
)

// NewRouter builds the configured Gin engine with centralized error handling and health routes.
func NewRouter(cfg config.Config, logger *slog.Logger, pinger health.Pinger) *gin.Engine {
	return NewRouterWithAuth(cfg, logger, pinger, nil)
}

// NewRouterWithAuth builds the configured Gin engine and optionally mounts API v1 auth routes.
func NewRouterWithAuth(cfg config.Config, logger *slog.Logger, pinger health.Pinger, authHandler *auth.Handler) *gin.Engine {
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

	return r
}
