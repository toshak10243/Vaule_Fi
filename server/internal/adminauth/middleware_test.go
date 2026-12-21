package adminauth

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestRequireRole_EnforcesDenyByDefaultMFAAndRBAC(t *testing.T) {
	gin.SetMode(gin.TestMode)

	r := gin.New()
	r.GET("/admin/audit", func(c *gin.Context) {
		// Optionally inject principal from test header.
		switch c.GetHeader("X-Test-Case") {
		case "no-mfa":
			c.Set(adminPrincipalKey, Principal{AdminUserID: "a1", Role: RoleSuperAdmin, MFAVerified: false})
		case "support":
			c.Set(adminPrincipalKey, Principal{AdminUserID: "a2", Role: RoleSupportAdmin, MFAVerified: true})
		case "audit":
			c.Set(adminPrincipalKey, Principal{AdminUserID: "a3", Role: RoleAuditViewer, MFAVerified: true})
		}
		c.Next()
	}, RequireRole(RoleSuperAdmin, RoleAuditViewer), func(c *gin.Context) {
		c.Status(http.StatusOK)
	})

	cases := []struct {
		name   string
		header string
		want   int
	}{
		{"unauthenticated rejected", "", http.StatusUnauthorized},
		{"mfa not verified rejected", "no-mfa", http.StatusForbidden},
		{"wrong role rejected", "support", http.StatusForbidden},
		{"authorized role allowed", "audit", http.StatusOK},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			w := httptest.NewRecorder()
			req := httptest.NewRequest(http.MethodGet, "/admin/audit", nil)
			if tc.header != "" {
				req.Header.Set("X-Test-Case", tc.header)
			}
			r.ServeHTTP(w, req)
			if w.Code != tc.want {
				t.Fatalf("got status %d, want %d", w.Code, tc.want)
			}
		})
	}
}
