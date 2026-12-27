"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import type {
  ConsumerUserMetadata,
  ConsumerUserStatus,
} from "@/lib/admin-auth";

export default function AdminUsersPage() {
  const [users, setUsers] = useState<ConsumerUserMetadata[]>([]);
  const [status, setStatus] = useState<"" | ConsumerUserStatus>("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadUsers = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const qs = new URLSearchParams({ limit: "50", offset: "0" });
      if (status) qs.set("status", status);
      const res = await fetch(`/api/admin/consumer-users?${qs.toString()}`, {
        cache: "no-store",
      });
      const body = await res.json();
      if (!res.ok) {
        setError(body?.error?.message ?? "Failed to load consumer accounts.");
        setUsers([]);
        return;
      }
      setUsers(Array.isArray(body?.data?.items) ? body.data.items : []);
    } catch {
      setError("Network error while loading consumer accounts.");
      setUsers([]);
    } finally {
      setLoading(false);
    }
  }, [status]);

  useEffect(() => {
    let active = true;
    const qs = new URLSearchParams({ limit: "50", offset: "0" });
    if (status) qs.set("status", status);
    fetch(`/api/admin/consumer-users?${qs.toString()}`, { cache: "no-store" })
      .then(async (res) => {
        const body = await res.json();
        if (!active) return;
        if (!res.ok) {
          setError(body?.error?.message ?? "Failed to load consumer accounts.");
          setUsers([]);
        } else {
          setError(null);
          setUsers(Array.isArray(body?.data?.items) ? body.data.items : []);
        }
      })
      .catch(() => {
        if (!active) return;
        setError("Network error while loading consumer accounts.");
        setUsers([]);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [status]);

  return (
    <main className="mx-auto max-w-5xl px-6 py-10">
      <header className="mb-6 flex flex-wrap items-center justify-between gap-4 border-b border-slate-200 pb-4">
        <div>
          <h1 className="text-2xl font-semibold text-slate-900">
            Consumer Accounts (Metadata Only)
          </h1>
          <p className="mt-1 text-sm text-slate-600">
            Identity lifecycle status only. Private local financial records are
            never transmitted to or stored on the server.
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
        <label className="text-sm font-medium text-slate-700" htmlFor="status">
          Status
        </label>
        <select
          id="status"
          value={status}
          onChange={(e) => setStatus(e.target.value as "" | ConsumerUserStatus)}
          className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm text-slate-900"
        >
          <option value="">All</option>
          <option value="active">Active</option>
          <option value="suspended">Suspended</option>
          <option value="deleted">Deleted</option>
        </select>
        <button
          type="button"
          onClick={() => void loadUsers()}
          className="rounded-lg bg-slate-900 px-3 py-1.5 text-sm font-medium text-white hover:bg-slate-800"
        >
          Refresh
        </button>
      </div>

      <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
        {loading ? (
          <p className="p-6 text-sm text-slate-500">Loading accounts…</p>
        ) : error ? (
          <p className="p-6 text-sm text-red-700" role="alert">
            {error}
          </p>
        ) : users.length === 0 ? (
          <p className="p-6 text-sm text-slate-500">
            No consumer accounts match the current filter.
          </p>
        ) : (
          <div className="overflow-x-auto">
            <table className="min-w-full divide-y divide-slate-200 text-left text-sm">
              <thead className="bg-slate-50 text-xs font-semibold uppercase tracking-wide text-slate-600">
                <tr>
                  <th className="px-4 py-3">User ID</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3">Email Verified</th>
                  <th className="px-4 py-3">Created</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {users.map((u) => (
                  <tr key={u.id}>
                    <td className="px-4 py-3 font-mono text-xs text-slate-900">
                      {u.id}
                    </td>
                    <td className="px-4 py-3 capitalize text-slate-700">
                      {u.status}
                    </td>
                    <td className="px-4 py-3 text-slate-700">
                      {u.email_verified ? "Yes" : "No"}
                    </td>
                    <td className="px-4 py-3 text-xs text-slate-500">
                      {u.created_at}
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
