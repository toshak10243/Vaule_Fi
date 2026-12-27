import Link from "next/link";

export default function AdminUsersPage() {
  return (
    <main className="mx-auto max-w-5xl px-6 py-10">
      <header className="mb-8 flex items-center justify-between border-b border-slate-200 pb-4">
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

      <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
        <p className="text-sm text-slate-700">
          Connected backend endpoint:{" "}
          <code className="rounded bg-slate-100 px-1.5 py-0.5 text-xs">
            GET /api/v1/admin/consumer-users
          </code>
        </p>
        <p className="mt-2 text-xs text-slate-500">
          Requires authenticated admin session with mandatory MFA and{" "}
          <code>super_admin</code> or <code>support_admin</code> role.
        </p>
      </section>
    </main>
  );
}
