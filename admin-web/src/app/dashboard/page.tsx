import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import {
  ADMIN_SESSION_COOKIE,
  canAccessAdminSection,
} from "@/lib/admin-session";
import { ADMIN_AUTH_ROUTES, type AdminPrincipal } from "@/lib/admin-auth";
import { AdminLogoutButton } from "@/components/auth/AdminLogoutButton";

const BACKEND_URL = process.env.VALUFI_API_BASE_URL ?? "http://127.0.0.1:8081";

export default async function AdminDashboardPage() {
  const jar = await cookies();
  const token = jar.get(ADMIN_SESSION_COOKIE)?.value;
  if (!token) {
    redirect("/login");
  }

  let principal: AdminPrincipal | null = null;
  try {
    const res = await fetch(`${BACKEND_URL}${ADMIN_AUTH_ROUTES.me}`, {
      method: "GET",
      headers: { Authorization: `Bearer ${token}` },
      cache: "no-store",
    });
    if (res.ok) {
      const payload = (await res.json()) as { data?: AdminPrincipal };
      principal = payload.data ?? null;
    }
  } catch {
    principal = null;
  }

  if (!principal || !principal.mfa_verified) {
    redirect("/login");
  }

  return (
    <main className="mx-auto max-w-4xl px-6 py-12">
      <div className="flex items-center justify-between gap-4">
        <h1 className="text-2xl font-semibold tracking-tight text-neutral-900 dark:text-neutral-100">
          ValuFi Admin Dashboard
        </h1>
        <AdminLogoutButton />
      </div>
      <p className="mt-2 text-sm text-neutral-600 dark:text-neutral-400">
        Signed in as{" "}
        <span className="font-mono">{principal.admin_user_id}</span> (
        {principal.role}). MFA verified server-side.
      </p>
      <nav aria-label="Admin sections" className="mt-6 flex flex-wrap gap-2">
        {canAccessAdminSection(principal.role, "/dashboard") && (
          <span className="rounded-md bg-neutral-100 px-3 py-1 text-xs font-medium dark:bg-neutral-800">
            Dashboard
          </span>
        )}
        {canAccessAdminSection(principal.role, "/admins") && (
          <span className="rounded-md bg-neutral-100 px-3 py-1 text-xs font-medium dark:bg-neutral-800">
            Administrators
          </span>
        )}
        {canAccessAdminSection(principal.role, "/audit") && (
          <span className="rounded-md bg-neutral-100 px-3 py-1 text-xs font-medium dark:bg-neutral-800">
            Audit Log
          </span>
        )}
      </nav>
      <p className="mt-6 text-xs text-neutral-500">
        Consumer financial records remain encrypted on-device and are never
        accessible here.
      </p>
    </main>
  );
}
