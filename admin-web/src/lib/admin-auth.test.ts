import { describe, expect, it } from "vitest";
import {
  ADMIN_AUTH_ROUTES,
  isValidTotpCode,
  normalizeAdminEmail,
} from "./admin-auth";

describe("admin-auth contracts", () => {
  it("normalizes admin email addresses", () => {
    expect(normalizeAdminEmail("  Admin@ValuFi.Example  ")).toBe(
      "admin@valufi.example",
    );
  });

  it("validates strict 6-digit TOTP codes", () => {
    expect(isValidTotpCode("123456")).toBe(true);
    expect(isValidTotpCode(" 654321 ")).toBe(true);
    expect(isValidTotpCode("12345")).toBe(false);
    expect(isValidTotpCode("1234567")).toBe(false);
    expect(isValidTotpCode("12ab56")).toBe(false);
  });

  it("exposes no public admin self-registration route", () => {
    const routes = Object.values(ADMIN_AUTH_ROUTES);
    expect(
      routes.some((r) => r.includes("signup") || r.includes("register")),
    ).toBe(false);
  });
});
