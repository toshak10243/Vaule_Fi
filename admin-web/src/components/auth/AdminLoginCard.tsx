"use client";

import { useState, type FormEvent } from "react";
import { isValidTotpCode, normalizeAdminEmail } from "@/lib/admin-auth";
import { AdminTotpEnrollCard } from "./AdminTotpEnrollCard";

export interface AdminLoginCardProps {
  onPrimaryLogin: (
    email: string,
    password: string,
  ) => Promise<{ auth_tx_id: string }>;
  onVerifyMfa: (authTxId: string, code: string) => Promise<void>;
}

/**
 * Isolated ValuFi Administrator login card (email/password + mandatory TOTP MFA).
 * Security invariants:
 * - Never stores tokens in localStorage or sessionStorage.
 * - Never exposes public administrator self-registration or MFA bypasses.
 */
export function AdminLoginCard({
  onPrimaryLogin,
  onVerifyMfa,
}: AdminLoginCardProps) {
  const [step, setStep] = useState<"primary" | "mfa" | "enroll">("primary");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [authTxId, setAuthTxId] = useState<string | null>(null);
  const [totpCode, setTotpCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function handlePrimarySubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    const norm = normalizeAdminEmail(email);
    if (!norm || !norm.includes("@")) {
      setError("Enter a valid administrator email address.");
      return;
    }
    if (password.length < 12) {
      setError("Password must be at least 12 characters.");
      return;
    }
    setBusy(true);
    try {
      const res = await onPrimaryLogin(norm, password);
      setAuthTxId(res.auth_tx_id);
      setPassword("");
      setStep("mfa");
    } catch {
      setError("Invalid administrator credentials.");
    } finally {
      setBusy(false);
    }
  }

  async function handleMfaSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    if (!authTxId || !isValidTotpCode(totpCode)) {
      setError("Enter a valid 6-digit authenticator code.");
      return;
    }
    setBusy(true);
    try {
      await onVerifyMfa(authTxId, totpCode.trim());
    } catch {
      setError("Invalid or expired verification code.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <section
      aria-label="Administrator Sign In"
      className="mx-auto w-full max-w-md rounded-2xl border border-neutral-200 bg-white p-8 shadow-sm dark:border-neutral-800 dark:bg-neutral-950"
    >
      <h1 className="text-xl font-semibold tracking-tight text-neutral-900 dark:text-neutral-100">
        ValuFi Admin Sign In
      </h1>
      <p className="mt-1 text-sm text-neutral-600 dark:text-neutral-400">
        {step === "primary"
          ? "Sign in with your authorized administrator account."
          : "Enter the 6-digit code from your authenticator app."}
      </p>

      {error && (
        <div
          role="alert"
          className="mt-4 rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700 dark:border-red-900/60 dark:bg-red-950/40 dark:text-red-300"
        >
          {error}
        </div>
      )}

      {step === "enroll" && authTxId ? (
        <div className="mt-4 space-y-3">
          <AdminTotpEnrollCard
            authTxId={authTxId}
            onConfirmed={() => {
              setError(null);
              setStep("mfa");
            }}
          />
          <button
            type="button"
            onClick={() => setStep("mfa")}
            className="w-full text-center text-xs text-neutral-600 underline dark:text-neutral-400"
          >
            Back to verification
          </button>
        </div>
      ) : step === "primary" ? (
        <form onSubmit={handlePrimarySubmit} className="mt-6 space-y-4">
          <div>
            <label htmlFor="admin-email" className="block text-sm font-medium">
              Email
            </label>
            <input
              id="admin-email"
              type="email"
              autoComplete="username"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className="mt-1 w-full rounded-lg border border-neutral-300 px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900"
              required
            />
          </div>
          <div>
            <label
              htmlFor="admin-password"
              className="block text-sm font-medium"
            >
              Password
            </label>
            <input
              id="admin-password"
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="mt-1 w-full rounded-lg border border-neutral-300 px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900"
              required
            />
          </div>
          <button
            type="submit"
            disabled={busy}
            className="w-full rounded-lg bg-neutral-900 px-4 py-2 text-sm font-medium text-white disabled:opacity-50 dark:bg-neutral-100 dark:text-neutral-900"
          >
            {busy ? "Verifying..." : "Continue"}
          </button>
        </form>
      ) : (
        <form onSubmit={handleMfaSubmit} className="mt-6 space-y-4">
          <div>
            <label htmlFor="admin-totp" className="block text-sm font-medium">
              6-digit authenticator code
            </label>
            <input
              id="admin-totp"
              type="text"
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              value={totpCode}
              onChange={(e) => setTotpCode(e.target.value)}
              className="mt-1 w-full rounded-lg border border-neutral-300 px-3 py-2 text-sm tracking-widest dark:border-neutral-700 dark:bg-neutral-900"
              required
            />
          </div>
          <button
            type="submit"
            disabled={busy}
            className="w-full rounded-lg bg-neutral-900 px-4 py-2 text-sm font-medium text-white disabled:opacity-50 dark:bg-neutral-100 dark:text-neutral-900"
          >
            {busy ? "Signing in..." : "Verify & Sign In"}
          </button>
          <button
            type="button"
            onClick={() => {
              setError(null);
              setStep("enroll");
            }}
            className="w-full text-center text-xs text-neutral-600 underline dark:text-neutral-400"
          >
            First time? Set up authenticator app
          </button>
        </form>
      )}
    </section>
  );
}
