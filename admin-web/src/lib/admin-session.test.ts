import { describe, expect, it } from "vitest";
import {
  buildSessionCookieOptions,
  canAccessAdminSection,
  isAllowedOrigin,
} from "./admin-session";

describe("admin-session security helpers", () => {
  it("enforces HttpOnly, SameSite=strict, and Secure on HTTPS", () => {
    const prod = buildSessionCookieOptions(true);
    expect(prod.httpOnly).toBe(true);
    expect(prod.secure).toBe(true);
    expect(prod.sameSite).toBe("strict");

    const local = buildSessionCookieOptions(false);
    expect(local.httpOnly).toBe(true);
    expect(local.secure).toBe(false);
  });

  it("validates origins strictly for CSRF protection", () => {
    const allow = ["https://admin.valufi.example"];
    expect(isAllowedOrigin("https://admin.valufi.example", allow)).toBe(true);
    expect(isAllowedOrigin("https://evil.example", allow)).toBe(false);
    expect(isAllowedOrigin(null, allow)).toBe(false);
  });

  it("enforces role-aware navigation boundaries", () => {
    expect(canAccessAdminSection("super_admin", "/admins")).toBe(true);
    expect(canAccessAdminSection("support_admin", "/admins")).toBe(false);
    expect(canAccessAdminSection("audit_viewer", "/audit")).toBe(true);
    expect(canAccessAdminSection("audit_viewer", "/admins")).toBe(false);
  });
});
