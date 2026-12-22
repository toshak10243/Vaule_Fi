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

export const ADMIN_AUTH_ROUTES = {
  login: "/api/v1/admin/auth/login",
  mfaEnroll: "/api/v1/admin/auth/mfa/enroll",
  mfaConfirm: "/api/v1/admin/auth/mfa/confirm",
  mfaVerify: "/api/v1/admin/auth/mfa/verify",
  logout: "/api/v1/admin/auth/logout",
  me: "/api/v1/admin/me",
  users: "/api/v1/admin/users",
} as const;

export function normalizeAdminEmail(raw: string): string {
  return raw.trim().toLowerCase();
}

export function isValidTotpCode(raw: string): boolean {
  return /^\d{6}$/.test(raw.trim());
}
