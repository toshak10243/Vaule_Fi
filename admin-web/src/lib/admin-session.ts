import type { AdminRole } from "./admin-auth";

export const ADMIN_SESSION_COOKIE = "valufi_admin_session";

export interface SessionCookieOptions {
  httpOnly: true;
  secure: boolean;
  sameSite: "lax" | "strict";
  path: "/";
  maxAge: number;
}

/**
 * Returns hardened cookie attributes for BFF-managed admin sessions.
 * Localhost HTTP development sets secure=false; HTTPS production MUST set secure=true.
 */
export function buildSessionCookieOptions(
  isHttps: boolean,
): SessionCookieOptions {
  return {
    httpOnly: true,
    secure: isHttps,
    sameSite: "strict",
    path: "/",
    maxAge: 8 * 60 * 60, // 8 hours
  };
}

/**
 * Validates Origin header against an explicit allowlist to mitigate CSRF.
 */
export function isAllowedOrigin(
  origin: string | null,
  allowedOrigins: readonly string[],
): boolean {
  if (!origin) return false;
  return allowedOrigins.includes(origin);
}

const ROLE_ALLOWLIST: Record<AdminRole, readonly string[]> = {
  super_admin: ["/dashboard", "/admins", "/audit", "/users"],
  support_admin: ["/dashboard", "/users"],
  audit_viewer: ["/dashboard", "/audit"],
};

/**
 * Client-side navigation helper (NOT a substitute for server-side RBAC).
 */
export function canAccessAdminSection(
  role: AdminRole,
  section: string,
): boolean {
  return ROLE_ALLOWLIST[role]?.includes(section) ?? false;
}
