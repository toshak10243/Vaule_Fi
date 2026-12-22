"use client";

import { useRouter } from "next/navigation";
import { AdminLoginCard } from "@/components/auth/AdminLoginCard";

/**
 * ValuFi Admin Web login route.
 * Communicates with server-side BFF endpoints so bearer tokens never enter
 * client-side JS, localStorage, or sessionStorage.
 */
export default function AdminLoginPage() {
  const router = useRouter();

  async function handlePrimaryLogin(email: string, password: string) {
    const res = await fetch("/api/admin/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      credentials: "same-origin",
      body: JSON.stringify({ email, password }),
    });
    if (!res.ok) {
      throw new Error("Primary login failed");
    }
    const payload = (await res.json()) as { data: { auth_tx_id: string } };
    return payload.data;
  }

  async function handleVerifyMfa(authTxId: string, code: string) {
    const res = await fetch("/api/admin/auth/mfa/verify", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      credentials: "same-origin",
      body: JSON.stringify({ auth_tx_id: authTxId, code }),
    });
    if (!res.ok) {
      throw new Error("MFA verification failed");
    }
    router.push("/");
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-neutral-50 px-4 py-12 dark:bg-neutral-950">
      <AdminLoginCard
        onPrimaryLogin={handlePrimaryLogin}
        onVerifyMfa={handleVerifyMfa}
      />
    </main>
  );
}
