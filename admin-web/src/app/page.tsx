import { AdminShell } from "@/components/shell/AdminShell";
import { Card, EmptyState } from "@/components/ui/primitives";

export default function FoundationPage() {
  return (
    <AdminShell>
      <div className="mx-auto flex max-w-4xl flex-col gap-6">
        <Card className="bg-[var(--vf-brand-deep)] text-white">
          <p className="text-xs font-semibold uppercase tracking-wide text-[#b4f1d1]">
            Early Development &middot; P0.06 Foundation
          </p>
          <h2 className="mt-2 text-2xl font-bold">ValuFi Admin Portal Shell</h2>
          <p className="mt-2 max-w-2xl text-sm text-white/85">
            This foundation verifies the responsive layout, Brand Kit assets,
            accessibility controls, and CI build pipeline. No authentication,
            RBAC actions, or live operational metrics are enabled yet.
          </p>
        </Card>

        <section
          aria-labelledby="privacy-heading"
          className="grid gap-4 md:grid-cols-2"
        >
          <Card>
            <h3
              id="privacy-heading"
              className="text-base font-semibold text-[var(--vf-text)]"
            >
              Local-First Privacy Boundary
            </h3>
            <p className="mt-2 text-sm text-[var(--vf-text-muted)]">
              Private financial records, balances, bank account details, cards,
              receipts, and encryption keys remain encrypted on each user&apos;s
              device. They are never accessible from this portal.
            </p>
          </Card>

          <Card>
            <h3 className="text-base font-semibold text-[var(--vf-text)]">
              Planned Server Metadata Scope
            </h3>
            <p className="mt-2 text-sm text-[var(--vf-text-muted)]">
              Future phases (P1/P6/P8) will add MFA-protected admin access for
              user metadata, referrals, app configuration, feature flags,
              support tickets, and append-only audit logs.
            </p>
          </Card>
        </section>

        <section aria-labelledby="modules-heading" className="grid gap-4">
          <h2
            id="modules-heading"
            className="text-sm font-semibold uppercase tracking-wide text-[var(--vf-text-muted)]"
          >
            Upcoming Modules (Not Yet Active)
          </h2>
          <div className="grid gap-4 md:grid-cols-2">
            <EmptyState
              badge="Phase P1"
              title="Admin Authentication & User Metadata"
              description="Separate phishing-resistant MFA login, RBAC roles, and safe user/referral listings will be implemented in P1."
            />
            <EmptyState
              badge="Phase P6"
              title="Config, Feature Flags & Support"
              description="Versioned configuration, announcements, support tickets, and audit inspection arrive in P6."
            />
          </div>
        </section>
      </div>
    </AdminShell>
  );
}
