package adminauth

import (
	"context"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/httpx"
)

const (
	defaultListLimit = 50
	maxListLimit     = 100
)

var allowedAuditOutcomes = map[string]bool{
	"success": true,
	"denied":  true,
	"failure": true,
}

var allowedConsumerStatuses = map[string]bool{
	"pending_verification": true,
	"active":               true,
	"disabled":             true,
	"deletion_pending":     true,
}

// DashboardMetrics contains aggregate, non-PII service metadata counts only.
// No consumer financial records, balances, or PII are ever returned.
type DashboardMetrics struct {
	TotalConsumerUsers    int64 `json:"total_consumer_users"`
	ActiveConsumerUsers   int64 `json:"active_consumer_users"`
	PendingConsumerUsers  int64 `json:"pending_consumer_users"`
	DisabledConsumerUsers int64 `json:"disabled_consumer_users"`
	TotalAdminUsers       int64 `json:"total_admin_users"`
	ActiveAdminUsers      int64 `json:"active_admin_users"`
	RecentAuditEvents24h  int64 `json:"recent_audit_events_24h"`
	DeniedAuditEvents24h  int64 `json:"denied_audit_events_24h"`
}

// AuditEventRecord is a sanitized audit log entry.
type AuditEventRecord struct {
	ID          string    `json:"id"`
	AdminUserID *string   `json:"admin_user_id,omitempty"`
	Action      string    `json:"action"`
	Outcome     string    `json:"outcome"`
	RequestID   string    `json:"request_id"`
	CreatedAt   time.Time `json:"created_at"`
}

// AuditLogFilter holds validated query filters for admin audit events.
type AuditLogFilter struct {
	Action      string
	Outcome     string
	AdminUserID string
	Limit       int
	Offset      int
}

// ConsumerUserMetadata exposes only identity lifecycle status metadata.
// Emails, names, credentials, and private financial data are intentionally excluded.
type ConsumerUserMetadata struct {
	ID            string     `json:"id"`
	Status        string     `json:"status"`
	EmailVerified bool       `json:"email_verified"`
	CreatedAt     time.Time  `json:"created_at"`
	LastLoginAt   *time.Time `json:"last_login_at,omitempty"`
}

// ConsumerUserFilter holds validated query filters for consumer user status metadata.
type ConsumerUserFilter struct {
	Status string
	Limit  int
	Offset int
}

// ValidatePagination parses limit and offset query parameters safely.
func ValidatePagination(rawLimit, rawOffset string) (limit, offset int, err error) {
	limit = defaultListLimit
	if strings.TrimSpace(rawLimit) != "" {
		v, parseErr := strconv.Atoi(strings.TrimSpace(rawLimit))
		if parseErr != nil || v < 1 || v > maxListLimit {
			return 0, 0, fmt.Errorf("limit must be an integer between 1 and %d", maxListLimit)
		}
		limit = v
	}
	offset = 0
	if strings.TrimSpace(rawOffset) != "" {
		v, parseErr := strconv.Atoi(strings.TrimSpace(rawOffset))
		if parseErr != nil || v < 0 {
			return 0, 0, fmt.Errorf("offset must be a non-negative integer")
		}
		offset = v
	}
	return limit, offset, nil
}

// ParseAuditLogFilter validates query parameters for listing admin audit events.
func ParseAuditLogFilter(action, outcome, adminUserID, rawLimit, rawOffset string) (AuditLogFilter, error) {
	limit, offset, err := ValidatePagination(rawLimit, rawOffset)
	if err != nil {
		return AuditLogFilter{}, err
	}
	cleanAction := strings.TrimSpace(action)
	if len(cleanAction) > 100 {
		return AuditLogFilter{}, fmt.Errorf("action filter is too long")
	}
	cleanOutcome := strings.TrimSpace(strings.ToLower(outcome))
	if cleanOutcome != "" && !allowedAuditOutcomes[cleanOutcome] {
		return AuditLogFilter{}, fmt.Errorf("outcome must be one of: success, denied, failure")
	}
	cleanAdminID := strings.TrimSpace(adminUserID)
	if len(cleanAdminID) > 64 {
		return AuditLogFilter{}, fmt.Errorf("admin_user_id filter is too long")
	}
	return AuditLogFilter{
		Action:      cleanAction,
		Outcome:     cleanOutcome,
		AdminUserID: cleanAdminID,
		Limit:       limit,
		Offset:      offset,
	}, nil
}

// ParseConsumerUserFilter validates query parameters for listing consumer user metadata.
func ParseConsumerUserFilter(status, rawLimit, rawOffset string) (ConsumerUserFilter, error) {
	limit, offset, err := ValidatePagination(rawLimit, rawOffset)
	if err != nil {
		return ConsumerUserFilter{}, err
	}
	cleanStatus := strings.TrimSpace(strings.ToLower(status))
	if cleanStatus != "" && !allowedConsumerStatuses[cleanStatus] {
		return ConsumerUserFilter{}, fmt.Errorf("invalid consumer user status filter")
	}
	return ConsumerUserFilter{
		Status: cleanStatus,
		Limit:  limit,
		Offset: offset,
	}, nil
}

func (s *Service) GetDashboardMetrics(ctx context.Context) (DashboardMetrics, error) {
	var m DashboardMetrics
	err := s.pool.QueryRow(ctx, `
		SELECT
			(SELECT COUNT(*) FROM users) AS total_consumer_users,
			(SELECT COUNT(*) FROM users WHERE status = 'active') AS active_consumer_users,
			(SELECT COUNT(*) FROM users WHERE status = 'pending_verification') AS pending_consumer_users,
			(SELECT COUNT(*) FROM users WHERE status = 'disabled') AS disabled_consumer_users,
			(SELECT COUNT(*) FROM admin_users) AS total_admin_users,
			(SELECT COUNT(*) FROM admin_users WHERE status = 'active') AS active_admin_users,
			(SELECT COUNT(*) FROM admin_audit_events WHERE created_at >= NOW() - INTERVAL '24 hours') AS recent_audit_events_24h,
			(SELECT COUNT(*) FROM admin_audit_events WHERE created_at >= NOW() - INTERVAL '24 hours' AND outcome = 'denied') AS denied_audit_events_24h
	`).Scan(
		&m.TotalConsumerUsers,
		&m.ActiveConsumerUsers,
		&m.PendingConsumerUsers,
		&m.DisabledConsumerUsers,
		&m.TotalAdminUsers,
		&m.ActiveAdminUsers,
		&m.RecentAuditEvents24h,
		&m.DeniedAuditEvents24h,
	)
	return m, err
}

func (s *Service) ListAuditEvents(ctx context.Context, filter AuditLogFilter) ([]AuditEventRecord, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id::text, admin_user_id::text, action, outcome, request_id, created_at
		FROM admin_audit_events
		WHERE ($1 = '' OR action = $1)
		  AND ($2 = '' OR outcome = $2)
		  AND ($3 = '' OR admin_user_id::text = $3)
		ORDER BY created_at DESC
		LIMIT $4 OFFSET $5
	`, filter.Action, filter.Outcome, filter.AdminUserID, filter.Limit, filter.Offset)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	events := make([]AuditEventRecord, 0)
	for rows.Next() {
		var ev AuditEventRecord
		if scanErr := rows.Scan(&ev.ID, &ev.AdminUserID, &ev.Action, &ev.Outcome, &ev.RequestID, &ev.CreatedAt); scanErr != nil {
			return nil, scanErr
		}
		events = append(events, ev)
	}
	return events, rows.Err()
}

func (s *Service) ListConsumerUsersMetadata(ctx context.Context, filter ConsumerUserFilter) ([]ConsumerUserMetadata, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id::text, status, (email_verified_at IS NOT NULL) AS email_verified, created_at, last_login_at
		FROM users
		WHERE ($1 = '' OR status = $1)
		ORDER BY created_at DESC
		LIMIT $2 OFFSET $3
	`, filter.Status, filter.Limit, filter.Offset)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	users := make([]ConsumerUserMetadata, 0)
	for rows.Next() {
		var u ConsumerUserMetadata
		if scanErr := rows.Scan(&u.ID, &u.Status, &u.EmailVerified, &u.CreatedAt, &u.LastLoginAt); scanErr != nil {
			return nil, scanErr
		}
		users = append(users, u)
	}
	return users, rows.Err()
}

func (h *Handler) DashboardMetricsHandler(c *gin.Context) {
	val, _ := c.Get(adminPrincipalKey)
	actor, _ := val.(Principal)

	metrics, err := h.svc.GetDashboardMetrics(c.Request.Context())
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not load dashboard metrics.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), actor.AdminUserID, "admin_dashboard_metrics_view", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, metrics)
}

func (h *Handler) ListAuditEventsHandler(c *gin.Context) {
	val, _ := c.Get(adminPrincipalKey)
	actor, _ := val.(Principal)

	filter, err := ParseAuditLogFilter(
		c.Query("action"),
		c.Query("outcome"),
		c.Query("admin_user_id"),
		c.Query("limit"),
		c.Query("offset"),
	)
	if err != nil {
		httpx.ValidationError(c, err.Error(), nil)
		return
	}
	events, err := h.svc.ListAuditEvents(c.Request.Context(), filter)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not load audit events.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), actor.AdminUserID, "admin_audit_events_list", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{
		"events": events,
		"limit":  filter.Limit,
		"offset": filter.Offset,
	})
}

func (h *Handler) ListConsumerUsersHandler(c *gin.Context) {
	val, _ := c.Get(adminPrincipalKey)
	actor, _ := val.(Principal)

	filter, err := ParseConsumerUserFilter(
		c.Query("status"),
		c.Query("limit"),
		c.Query("offset"),
	)
	if err != nil {
		httpx.ValidationError(c, err.Error(), nil)
		return
	}
	users, err := h.svc.ListConsumerUsersMetadata(c.Request.Context(), filter)
	if err != nil {
		httpx.Error(c, http.StatusInternalServerError, httpx.CodeInternalError, "Could not load consumer user metadata.")
		return
	}
	_ = h.svc.RecordAudit(c.Request.Context(), actor.AdminUserID, "admin_consumer_users_list", "success", c.GetString("request_id"))
	httpx.OK(c, http.StatusOK, gin.H{
		"users":  users,
		"limit":  filter.Limit,
		"offset": filter.Offset,
	})
}
