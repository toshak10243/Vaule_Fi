import Link from "next/link";
import type { ReactNode } from "react";
import { ADMIN_BRAND, ADMIN_NAV_ITEMS, getPublicApiLabel } from "@/lib/config";

export function AdminShell({ children }: { children: ReactNode }) {
  const envLabel = getPublicApiLabel();

  return (
    <div className="min-h-screen bg-[var(--vf-bg)] text-[var(--vf-text)]">
      <a
        href="#main-content"
        className="sr-only focus:not-sr-only focus:fixed focus:top-3 focus:left-3 focus:z-50 focus:rounded-lg focus:bg-[var(--vf-brand-deep)] focus:px-4 focus:py-2 focus:text-sm focus:font-medium focus:text-white"
      >
        Skip to main content
      </a>

      <div className="mx-auto flex min-h-screen max-w-7xl flex-col md:flex-row">
        <aside
          aria-label="Admin navigation"
          className="border-b border-[var(--vf-border)] bg-[var(--vf-brand-deep)] px-5 py-6 text-white md:w-64 md:shrink-0 md:border-r md:border-b-0"
        >
          <div className="flex items-center gap-3">
            {/* Official Brand Kit logo for dark surfaces */}
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src="/branding/admin_logo_dark.svg"
              alt="ValuFi"
              className="h-8 w-auto"
            />
          </div>
          <p className="mt-2 text-xs text-[#b4f1d1]">{ADMIN_BRAND.tagline}</p>

          <nav className="mt-6 flex flex-wrap gap-1 md:flex-col">
            {ADMIN_NAV_ITEMS.map((item) => {
              const isReady = item.status === "ready";
              return (
                <Link
                  key={item.id}
                  href={item.href}
                  aria-disabled={!isReady}
                  className={`flex items-center justify-between rounded-xl px-3 py-2 text-sm font-medium focus:outline-none focus:ring-2 focus:ring-[#52dda0] ${
                    isReady
                      ? "bg-[#12392f] text-white"
                      : "cursor-not-allowed text-white/60 hover:text-white/75"
                  }`}
                >
                  <span>{item.label}</span>
                  <span className="rounded-md bg-white/10 px-1.5 py-0.5 text-[11px]">
                    {item.phase}
                  </span>
                </Link>
              );
            })}
          </nav>
        </aside>

        <div className="flex flex-1 flex-col">
          <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[var(--vf-border)] bg-[var(--vf-surface)] px-6 py-4">
            <div>
              <h1 className="text-lg font-semibold text-[var(--vf-text)]">
                {ADMIN_BRAND.name}
              </h1>
              <p className="text-xs text-[var(--vf-text-muted)]">
                Metadata-only operations shell &middot; Phase P0.06 Foundation
              </p>
            </div>
            <span className="inline-flex items-center rounded-full border border-[var(--vf-border)] bg-[var(--vf-surface-alt)] px-3 py-1 text-xs font-medium text-[var(--vf-text-muted)]">
              {envLabel}
            </span>
          </header>

          <main id="main-content" className="flex-1 p-6">
            {children}
          </main>
        </div>
      </div>
    </div>
  );
}
