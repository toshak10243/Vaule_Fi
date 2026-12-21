package middleware

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

// PrincipalContextKey stores the authenticated Principal on Gin context.
const PrincipalContextKey = "auth_principal"

// Principal represents the verified caller identity extracted from an access token.
// Handlers must always scope resources using Principal.UserID — never client-supplied user IDs.
type Principal struct {
	UserID    string
	SessionID string
	DeviceID  string
}

// AccessTokenValidator decouples middleware from the concrete token package.
type AccessTokenValidator interface {
	ValidateAccessToken(rawToken string) (Principal, error)
}

// RequireAuth strictly parses `Authorization: Bearer <token>`, validates the token,
// and attaches Principal to the request context. Returns consistent 401 envelopes on failure.
func RequireAuth(validator AccessTokenValidator) gin.HandlerFunc {
	return func(c *gin.Context) {
		if validator == nil {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
			c.Abort()
			return
		}

		authHeader := c.GetHeader("Authorization")
		if authHeader == "" {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
			c.Abort()
			return
		}

		scheme, token, found := strings.Cut(authHeader, " ")
		if !found || !strings.EqualFold(scheme, "Bearer") {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
			c.Abort()
			return
		}
		token = strings.TrimSpace(token)
		if token == "" || strings.ContainsAny(token, " \t\r\n") {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Authentication required.")
			c.Abort()
			return
		}

		principal, err := validator.ValidateAccessToken(token)
		if err != nil || principal.UserID == "" {
			httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired access token.")
			c.Abort()
			return
		}

		c.Set(PrincipalContextKey, principal)
		c.Next()
	}
}

// GetPrincipal retrieves the authenticated Principal set by RequireAuth.
func GetPrincipal(c *gin.Context) (Principal, bool) {
	if c == nil {
		return Principal{}, false
	}
	v, ok := c.Get(PrincipalContextKey)
	if !ok {
		return Principal{}, false
	}
	p, ok := v.(Principal)
	return p, ok
}
