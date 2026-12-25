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
	admin.POST("/auth/mfa/enroll", h.bodyLimited(h.EnrollMFA))
	admin.POST("/auth/mfa/confirm", h.bodyLimited(h.ConfirmMFA))
	admin.POST("/auth/mfa/verify", h.bodyLimited(h.VerifyMFA))

	protected := admin.Group("")
	protected.Use(h.svc.RequireSession())
	protected.GET("/me", h.Me)
	protected.POST("/auth/logout", h.Logout)
	protected.POST("/users", RequireRole(RoleSuperAdmin), h.ProvisionAdminHandler)
	protected.GET("/dashboard/metrics", RequireRole(RoleSuperAdmin, RoleSupportAdmin, RoleAuditViewer), h.DashboardMetricsHandler)
	protected.GET("/audit-events", RequireRole(RoleSuperAdmin, RoleAuditViewer), h.ListAuditEventsHandler)
	protected.GET("/consumer-users", RequireRole(RoleSuperAdmin, RoleSupportAdmin), h.ListConsumerUsersHandler)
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
	if err := h.svc.CheckAndRecordLoginAttempt(
		c.Request.Context(),
		req.Email,
		c.ClientIP(),
		DefaultMaxLoginAttemptsPerAccount,
		DefaultMaxLoginAttemptsPerIP,
		DefaultLoginRateLimitWindow,
	); err != nil {
		if errors.Is(err, ErrRateLimited) {
			_ = h.svc.RecordAudit(c.Request.Context(), "", "admin_primary_login", "denied", c.GetString("request_id"))
			httpx.Error(c, http.StatusTooManyRequests, "RATE_LIMITED", "Too many login attempts. Try again later.")
			return
		}
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "An unexpected error occurred.")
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

type enrollMFARequest struct {
	AuthTxID string `json:"auth_tx_id"`
}

func (h *Handler) EnrollMFA(c *gin.Context) {
	var req enrollMFARequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil || req.AuthTxID == "" {
		httpx.ValidationError(c, "Valid auth_tx_id is required.", nil)
		return
	}
	var adminID, email string
	if err := h.svc.pool.QueryRow(c.Request.Context(), `
		SELECT u.id::text, u.email
		FROM admin_auth_transactions t
		JOIN admin_users u ON u.id = t.admin_user_id
		WHERE t.id = $1 AND t.consumed_at IS NULL AND t.expires_at > NOW() AND u.status = 'active'
	`, req.AuthTxID).Scan(&adminID, &email); err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired authentication transaction.")
		return
	}
	uri, err := h.svc.BeginTOTPEnrollment(c.Request.Context(), h.encKey, adminID, email)
	if err != nil {
		httpx.Error(c, http.StatusConflict, httpx.CodeConflict, "Could not start MFA enrollment.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), adminID, "admin_mfa_enroll", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{"otpauth_uri": uri})
}

func (h *Handler) ConfirmMFA(c *gin.Context) {
	var req verifyMFARequest
	dec := json.NewDecoder(c.Request.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil || req.AuthTxID == "" || req.Code == "" {
		httpx.ValidationError(c, "Valid auth_tx_id and code are required.", nil)
		return
	}
	var adminID string
	if err := h.svc.pool.QueryRow(c.Request.Context(), `
		SELECT u.id::text
		FROM admin_auth_transactions t
		JOIN admin_users u ON u.id = t.admin_user_id
		WHERE t.id = $1 AND t.consumed_at IS NULL AND t.expires_at > NOW() AND u.status = 'active'
	`, req.AuthTxID).Scan(&adminID); err != nil {
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid or expired authentication transaction.")
		return
	}
	if err := h.svc.ConfirmTOTPEnrollment(c.Request.Context(), h.encKey, adminID, req.Code); err != nil {
		_ = h.svc.RecordAudit(c.Request.Context(), adminID, "admin_mfa_confirm", "failure", c.GetString("request_id"))
		httpx.Error(c, http.StatusUnauthorized, httpx.CodeUnauthorized, "Invalid MFA confirmation code.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), adminID, "admin_mfa_confirm", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{"mfa_confirmed": true})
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
