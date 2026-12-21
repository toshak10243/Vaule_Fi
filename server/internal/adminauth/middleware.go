package adminauth

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

const (
	RoleSuperAdmin   = "super_admin"
	RoleSupportAdmin = "support_admin"
	RoleAuditViewer  = "audit_viewer"

	adminPrincipalKey = "valufi.admin_principal"
)

var (
	ErrUnauthorized = errors.New("admin authentication required")
	ErrForbidden    = errors.New("insufficient admin permissions")
)

// Principal represents a verified administrator session (strictly isolated from consumer Principal).
type Principal struct {
	AdminUserID string
	SessionID   string
	Role        string
	MFAVerified bool
}

// RequireRole enforces deny-by-default RBAC and mandatory MFA on admin routes.
func RequireRole(allowedRoles ...string) gin.HandlerFunc {
	allowed := make(map[string]bool, len(allowedRoles))
	for _, r := range allowedRoles {
		allowed[r] = true
	}
	return func(c *gin.Context) {
		val, exists := c.Get(adminPrincipalKey)
		if !exists {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
			c.Abort()
			return
		}
		p, ok := val.(Principal)
		if !ok || !p.MFAVerified || !allowed[p.Role] {
			httpx.Error(c, http.StatusForbidden, httpx.CodeForbidden, "Insufficient admin permissions.")
			c.Abort()
			return
		}
		c.Next()
	}
}
