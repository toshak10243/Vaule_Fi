package health

import (
	"context"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

// Pinger abstracts database readiness checks so handlers are unit-testable.
type Pinger interface {
	Ping(ctx context.Context) error
}

// Handler serves non-sensitive liveness and database readiness endpoints.
type Handler struct {
	pinger  Pinger
	timeout time.Duration
}

// NewHandler creates a health handler with a bounded readiness check timeout.
func NewHandler(pinger Pinger, timeout time.Duration) *Handler {
	if timeout <= 0 {
		timeout = 2 * time.Second
	}
	return &Handler{
		pinger:  pinger,
		timeout: timeout,
	}
}

// RegisterRoutes mounts liveness and readiness endpoints on the provided router group.
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/health/live", h.Live)
	rg.GET("/health/ready", h.Ready)
}

// Live reports whether the API process is running.
func (h *Handler) Live(c *gin.Context) {
	httpx.OK(c, http.StatusOK, gin.H{
		"status": "ok",
	})
}

// Ready checks whether required backend dependencies (PostgreSQL) are reachable.
// Raw dependency errors are intentionally suppressed from client responses.
func (h *Handler) Ready(c *gin.Context) {
	if h.pinger == nil {
		httpx.Error(c, http.StatusServiceUnavailable, httpx.CodeServiceUnavailable, "Service is not ready.")
		return
	}

	ctx, cancel := context.WithTimeout(c.Request.Context(), h.timeout)
	defer cancel()

	if err := h.pinger.Ping(ctx); err != nil {
		httpx.Error(c, http.StatusServiceUnavailable, httpx.CodeServiceUnavailable, "Service is not ready.")
		return
	}

	httpx.OK(c, http.StatusOK, gin.H{
		"status":   "ready",
		"database": "ok",
	})
}
