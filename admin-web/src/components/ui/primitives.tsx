import type { ReactNode } from "react";

interface CardProps {
  children: ReactNode;
  className?: string;
}

export function Card({ children, className = "" }: CardProps) {
  return (
    <div
      className={`rounded-2xl border border-[var(--vf-border)] bg-[var(--vf-surface)] p-5 ${className}`}
    >
      {children}
    </div>
  );
}

interface EmptyStateProps {
  title: string;
  description: string;
  badge?: string;
}

export function EmptyState({ title, description, badge }: EmptyStateProps) {
  return (
    <Card className="flex flex-col items-start gap-2 bg-[var(--vf-surface-alt)]">
      {badge ? (
        <span className="inline-flex items-center rounded-full border border-[var(--vf-border)] bg-[var(--vf-surface)] px-2.5 py-0.5 text-xs font-medium text-[var(--vf-text-muted)]">
          {badge}
        </span>
      ) : null}
      <h3 className="text-base font-semibold text-[var(--vf-text)]">{title}</h3>
      <p className="text-sm text-[var(--vf-text-muted)]">{description}</p>
    </Card>
  );
}

export function LoadingState({ label = "Loading..." }: { label?: string }) {
  return (
    <div
      role="status"
      aria-live="polite"
      className="flex items-center gap-3 rounded-xl border border-[var(--vf-border)] bg-[var(--vf-surface)] p-4 text-sm text-[var(--vf-text-muted)]"
    >
      <span
        aria-hidden="true"
        className="inline-block h-4 w-4 animate-spin rounded-full border-2 border-[var(--vf-border)] border-t-[var(--vf-primary)]"
      />
      <span>{label}</span>
    </div>
  );
}

export function ErrorState({
  title,
  description,
}: {
  title: string;
  description: string;
}) {
  return (
    <div
      role="alert"
      className="rounded-xl border border-[var(--vf-danger)]/40 bg-[var(--vf-surface)] p-4"
    >
      <p className="text-sm font-semibold text-[var(--vf-danger)]">{title}</p>
      <p className="mt-1 text-sm text-[var(--vf-text-muted)]">{description}</p>
    </div>
  );
}
