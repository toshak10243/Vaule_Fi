package adminauth

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

const maxAdminBodyBytes int64 = 16 << 10

type Handler struct {
	svc    *Service
	encKey []byte
}

func NewHandler(svc *Service, encKey []byte) *Handler {
	copied := make([]byte, len(encKey))
	copy(copied, encKey)
	return &Handler{svc: svc, encKey: copied}
}

// RegisterRoutes mounts isolated administrator authentication endpoints under /api/v1/admin.
// There is intentionally NO public administrator self-registration endpoint.
func (h *Handler) RegisterRoutes(apiV1 *gin.RouterGroup) {
	admin := apiV1.Group("/admin")
	admin.POST("/auth/login", h.bodyLimited(h.LoginPrimary))
	admin.POST("/auth/mfa/verify", h.bodyLimited(h.VerifyMFA))

	protected := admin.Group("")
	protected.Use(h.svc.RequireSession())
	protected.GET("/me", h.Me)
	protected.POST("/auth/logout", h.Logout)
	protected.POST("/users", RequireRole(RoleSuperAdmin), h.ProvisionAdminHandler)
}

func (h *Handler) bodyLimited(next gin.HandlerFunc) gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxAdminBodyBytes)
		next(c)
	}
}

type primaryLoginRequest struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

func (h *Handler) LoginPrimary(c *gin.Context) {
	var req primaryLoginRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	txID, adminID, err := h.svc.AuthenticatePrimary(c.Request.Context(), req.Email, req.Password)
	if err != nil {
		_ = h.svc.RecordAudit(c.Request.Context(), "", "admin_primary_login", "denied", c.GetString("request_id"))
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid administrator credentials.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), adminID, "admin_primary_login", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{
		"auth_tx_id":   txID,
		"mfa_required": true,
	})
}

type verifyMFARequest struct {
	AuthTxID string `json:"auth_tx_id"`
	Code     string `json:"code"`
}

func (h *Handler) VerifyMFA(c *gin.Context) {
	var req verifyMFARequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	token, err := h.svc.CompleteMFAAndIssueSession(c.Request.Context(), h.encKey, req.AuthTxID, req.Code)
	if err != nil {
		outcome := "failure"
		if errors.Is(err, ErrTOTPReplayRejected) || errors.Is(err, ErrAuthTxMaxAttempts) {
			outcome = "denied"
		}
		_ = h.svc.RecordAudit(c.Request.Context(), "", "admin_mfa_verify", outcome, c.GetString("request_id"))
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired MFA verification.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), "", "admin_mfa_verify", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{
		"session_token": token,
	})
}

func (h *Handler) Me(c *gin.Context) {
	val, exists := c.Get(adminPrincipalKey)
	if !exists {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
		return
	}
	p, ok := val.(Principal)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
		return
	}
	httpx.OK(c, http.StatusOK, gin.H{
		"admin_user_id": p.AdminUserID,
		"role":          p.Role,
		"mfa_verified":  p.MFAVerified,
	})
}

func (h *Handler) Logout(c *gin.Context) {
	val, exists := c.Get(adminPrincipalKey)
	if !exists {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
		return
	}
	p, ok := val.(Principal)
	if !ok {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Admin authentication required.")
		return
	}
	_ = h.svc.RevokeSession(c.Request.Context(), p.SessionID)
	_ = h.svc.RecordAudit(c.Request.Context(), p.AdminUserID, "admin_logout", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{"revoked": true})
}

type provisionAdminRequest struct {
	Email       string `json:"email"`
	DisplayName string `json:"display_name"`
	Password    string `json:"password"`
	Role        string `json:"role"`
}

func (h *Handler) ProvisionAdminHandler(c *gin.Context) {
	val, _ := c.Get(adminPrincipalKey)
	actor, _ := val.(Principal)

	var req provisionAdminRequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		httpx.ValidationError(c, "Check the request body.", nil)
		return
	}
	created, err := h.svc.ProvisionAdmin(c.Request.Context(), req.Email, req.DisplayName, req.Password, req.Role)
	if err != nil {
		_ = h.svc.RecordAudit(c.Request.Context(), actor.AdminUserID, "admin_provision", "denied", c.GetString("request_id"))
		httpx.ValidationError(c, "Could not provision administrator account.", nil)
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), actor.AdminUserID, "admin_provision", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusCreated, gin.H{
		"admin_user_id": created.ID.String(),
		"email":         created.Email,
		"role":          created.Role,
	})
}
