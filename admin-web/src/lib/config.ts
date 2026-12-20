/**
 * Public, non-secret runtime configuration and metadata navigation contracts
 * for the ValuFi Admin Web foundation (P0.06).
 *
 * Security boundary: admin-web manages identity, referrals, config, support,
 * and audit metadata only. It has NO access to user financial records,
 * balances, bank details, receipts, or local encryption keys.
 */

export interface AdminNavItem {
  readonly id: string;
  readonly label: string;
  readonly href: string;
  readonly status: "ready" | "planned";
  readonly phase: string;
}

export const ADMIN_BRAND = {
  name: "ValuFi Admin",
  tagline: "Governance & Operations Portal",
  environment: process.env.NEXT_PUBLIC_APP_ENV ?? "development",
} as const;

export const ADMIN_NAV_ITEMS: readonly AdminNavItem[] = [
  {
    id: "overview",
    label: "Foundation",
    href: "/",
    status: "ready",
    phase: "P0.06",
  },
  {
    id: "users",
    label: "Users & Metadata",
    href: "#users",
    status: "planned",
    phase: "P1",
  },
  {
    id: "referrals",
    label: "Referrals",
    href: "#referrals",
    status: "planned",
    phase: "P1",
  },
  {
    id: "config",
    label: "Config & Flags",
    href: "#config",
    status: "planned",
    phase: "P6",
  },
  {
    id: "support",
    label: "Support & Audit",
    href: "#support",
    status: "planned",
    phase: "P6",
  },
] as const;

export function getPublicApiLabel(): string {
  const env = process.env.NEXT_PUBLIC_APP_ENV ?? "development";
  return env === "production" ? "Production" : "Development (local)";
}
