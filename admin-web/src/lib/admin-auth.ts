/**
 * ValuFi Admin Web — Authentication API Contracts & Validation Helpers.
 *
 * Security invariants:
 * - Admin session tokens must NEVER be stored in localStorage or sessionStorage.
 * - Production browser sessions must use HttpOnly, Secure, SameSite cookies with CSRF protection.
 * - No public administrator self-registration or MFA bypass routes exist.
 */

export type AdminRole = "super_admin" | "support_admin" | "audit_viewer";

export interface AdminPrincipal {
  admin_user_id: string;
  role: AdminRole;
  mfa_verified: boolean;
}

export interface PrimaryLoginResponse {
  auth_tx_id: string;
  mfa_required: true;
}

export type AuditOutcome = "success" | "denied" | "failure";

export type ConsumerUserStatus =
  | "pending_verification"
  | "active"
  | "disabled"
  | "deletion_pending";

export interface AdminDashboardMetrics {
  total_consumer_users: number;
  active_consumer_users: number;
  pending_consumer_users: number;
  disabled_consumer_users: number;
  total_admin_users: number;
  active_admin_users: number;
  recent_audit_events_24h: number;
  denied_audit_events_24h: number;
}

export interface AdminAuditEvent {
  id: string;
  admin_user_id?: string;
  action: string;
  outcome: AuditOutcome;
  request_id: string;
  created_at: string;
}

export interface ConsumerUserMetadata {
  id: string;
  status: ConsumerUserStatus;
  email_verified: boolean;
  created_at: string;
  last_login_at?: string;
}

export const ADMIN_AUTH_ROUTES = {
  login: "/api/v1/admin/auth/login",
  mfaEnroll: "/api/v1/admin/auth/mfa/enroll",
  mfaConfirm: "/api/v1/admin/auth/mfa/confirm",
  mfaVerify: "/api/v1/admin/auth/mfa/verify",
  logout: "/api/v1/admin/auth/logout",
  me: "/api/v1/admin/me",
  users: "/api/v1/admin/users",
  dashboardMetrics: "/api/v1/admin/dashboard/metrics",
  auditEvents: "/api/v1/admin/audit-events",
  consumerUsers: "/api/v1/admin/consumer-users",
} as const;

export function normalizeAdminEmail(raw: string): string {
  return raw.trim().toLowerCase();
}

export function isValidTotpCode(raw: string): boolean {
  return /^\d{6}$/.test(raw.trim());
}
