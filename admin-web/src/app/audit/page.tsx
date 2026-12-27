"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import type { AdminAuditEvent, AuditOutcome } from "@/lib/admin-auth";

export default function AdminAuditPage() {
  const [events, setEvents] = useState<AdminAuditEvent[]>([]);
  const [action, setAction] = useState("");
  const [outcome, setOutcome] = useState<"" | AuditOutcome>("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadEvents = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const qs = new URLSearchParams({ limit: "50", offset: "0" });
      if (action.trim()) qs.set("action", action.trim());
      if (outcome) qs.set("outcome", outcome);
      const res = await fetch(`/api/admin/audit-events?${qs.toString()}`, {
        cache: "no-store",
      });
      const body = await res.json();
      if (!res.ok) {
        setError(body?.error?.message ?? "Failed to load audit events.");
        setEvents([]);
        return;
      }
      setEvents(Array.isArray(body?.data?.items) ? body.data.items : []);
    } catch {
      setError("Network error while loading audit events.");
      setEvents([]);
    } finally {
      setLoading(false);
    }
  }, [action, outcome]);

  useEffect(() => {
    let active = true;
    const qs = new URLSearchParams({ limit: "50", offset: "0" });
    if (action.trim()) qs.set("action", action.trim());
    if (outcome) qs.set("outcome", outcome);
    fetch(`/api/admin/audit-events?${qs.toString()}`, { cache: "no-store" })
      .then(async (res) => {
        const body = await res.json();
        if (!active) return;
        if (!res.ok) {
          setError(body?.error?.message ?? "Failed to load audit events.");
          setEvents([]);
        } else {
          setError(null);
          setEvents(Array.isArray(body?.data?.items) ? body.data.items : []);
        }
      })
      .catch(() => {
        if (!active) return;
        setError("Network error while loading audit events.");
        setEvents([]);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [action, outcome]);

  return (
    <main className="mx-auto max-w-5xl px-6 py-10">
      <header className="mb-6 flex flex-wrap items-center justify-between gap-4 border-b border-slate-200 pb-4">
        <div>
          <h1 className="text-2xl font-semibold text-slate-900">
            Audit Log Explorer
          </h1>
          <p className="mt-1 text-sm text-slate-600">
            Filterable administrative security and lifecycle events. No secrets
            or private financial payloads are logged.
          </p>
        </div>
        <Link
          href="/dashboard"
          className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-50"
        >
          Back to Dashboard
        </Link>
      </header>

      <div className="mb-4 flex flex-wrap items-center gap-3">
        <input
          type="text"
          value={action}
          onChange={(e) => setAction(e.target.value)}
          placeholder="Filter by action…"
          aria-label="Filter by action"
          className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm text-slate-900"
        />
        <select
          aria-label="Filter by outcome"
          value={outcome}
          onChange={(e) => setOutcome(e.target.value as "" | AuditOutcome)}
          className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm text-slate-900"
        >
          <option value="">All outcomes</option>
          <option value="success">Success</option>
          <option value="failure">Failure</option>
          <option value="denied">Denied</option>
        </select>
        <button
          type="button"
          onClick={() => void loadEvents()}
          className="rounded-lg bg-slate-900 px-3 py-1.5 text-sm font-medium text-white hover:bg-slate-800"
        >
          Apply
        </button>
      </div>

      <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
        {loading ? (
          <p className="p-6 text-sm text-slate-500">Loading audit events…</p>
        ) : error ? (
          <p className="p-6 text-sm text-red-700" role="alert">
            {error}
          </p>
        ) : events.length === 0 ? (
          <p className="p-6 text-sm text-slate-500">
            No audit events match the current filter.
          </p>
        ) : (
          <div className="overflow-x-auto">
            <table className="min-w-full divide-y divide-slate-200 text-left text-sm">
              <thead className="bg-slate-50 text-xs font-semibold uppercase tracking-wide text-slate-600">
                <tr>
                  <th className="px-4 py-3">Action</th>
                  <th className="px-4 py-3">Outcome</th>
                  <th className="px-4 py-3">Admin ID</th>
                  <th className="px-4 py-3">Timestamp</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {events.map((ev) => (
                  <tr key={ev.id}>
                    <td className="px-4 py-3 font-mono text-xs text-slate-900">
                      {ev.action}
                    </td>
                    <td className="px-4 py-3 capitalize text-slate-700">
                      {ev.outcome}
                    </td>
                    <td className="px-4 py-3 font-mono text-xs text-slate-600">
                      {ev.admin_user_id ?? "—"}
                    </td>
                    <td className="px-4 py-3 text-xs text-slate-500">
                      {ev.created_at}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </main>
  );
}
