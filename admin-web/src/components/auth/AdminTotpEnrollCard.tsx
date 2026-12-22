"use client";

import { useEffect, useState, type FormEvent } from "react";
import QRCode from "qrcode";
import { isValidTotpCode } from "@/lib/admin-auth";

export interface AdminTotpEnrollCardProps {
  authTxId: string;
  onConfirmed: () => void;
}

/**
 * Local-only TOTP enrollment & confirmation card.
 * Security invariant: never transmits TOTP secrets or otpauth URIs to any external QR service.
 */
export function AdminTotpEnrollCard({
  authTxId,
  onConfirmed,
}: AdminTotpEnrollCardProps) {
  const [otpauthUri, setOtpauthUri] = useState<string | null>(null);
  const [qrDataUrl, setQrDataUrl] = useState<string | null>(null);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    if (!otpauthUri) {
      return;
    }
    QRCode.toDataURL(otpauthUri, {
      errorCorrectionLevel: "M",
      margin: 2,
      width: 200,
    })
      .then((url) => {
        if (active) setQrDataUrl(url);
      })
      .catch(() => {
        if (active) setQrDataUrl(null);
      });
    return () => {
      active = false;
    };
  }, [otpauthUri]);

  const manualSecret = (() => {
    if (!otpauthUri) return null;
    try {
      return new URL(otpauthUri).searchParams.get("secret");
    } catch {
      return null;
    }
  })();

  async function handleEnroll() {
    setError(null);
    setBusy(true);
    try {
      const res = await fetch("/api/admin/auth/mfa/enroll", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        credentials: "same-origin",
        body: JSON.stringify({ auth_tx_id: authTxId }),
      });
      if (!res.ok) {
        setError("Could not start MFA enrollment.");
        return;
      }
      const payload = (await res.json()) as { data?: { otpauth_uri?: string } };
      if (!payload.data?.otpauth_uri) {
        setError("Missing enrollment URI from server.");
        return;
      }
      setOtpauthUri(payload.data.otpauth_uri);
    } finally {
      setBusy(false);
    }
  }

  async function handleConfirm(e: FormEvent) {
    e.preventDefault();
    setError(null);
    if (!isValidTotpCode(code)) {
      setError("Enter a valid 6-digit authenticator code.");
      return;
    }
    setBusy(true);
    try {
      const res = await fetch("/api/admin/auth/mfa/confirm", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        credentials: "same-origin",
        body: JSON.stringify({ auth_tx_id: authTxId, code: code.trim() }),
      });
      if (!res.ok) {
        setError("Invalid confirmation code.");
        return;
      }
      setOtpauthUri(null);
      setQrDataUrl(null);
      setCode("");
      onConfirmed();
    } finally {
      setBusy(false);
    }
  }

  return (
    <section
      aria-label="MFA Enrollment"
      className="mx-auto w-full max-w-md rounded-2xl border border-neutral-200 bg-white p-8 shadow-sm dark:border-neutral-800 dark:bg-neutral-950"
    >
      <h2 className="text-lg font-semibold">Set Up Authenticator App</h2>
      <p className="mt-1 text-sm text-neutral-600 dark:text-neutral-400">
        Your secret is kept strictly local and never sent to external QR
        services.
      </p>

      {error && (
        <div
          role="alert"
          className="mt-4 rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700 dark:border-red-900/60 dark:bg-red-950/40 dark:text-red-300"
        >
          {error}
        </div>
      )}

      {!otpauthUri ? (
        <button
          type="button"
          onClick={handleEnroll}
          disabled={busy}
          className="mt-6 w-full rounded-lg bg-neutral-900 px-4 py-2 text-sm font-medium text-white disabled:opacity-50 dark:bg-neutral-100 dark:text-neutral-900"
        >
          {busy ? "Generating..." : "Generate Authenticator Secret"}
        </button>
      ) : (
        <form onSubmit={handleConfirm} className="mt-6 space-y-4">
          {qrDataUrl && (
            <div className="flex justify-center rounded-lg bg-white p-3">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={qrDataUrl}
                alt="Authenticator setup QR code"
                width={200}
                height={200}
              />
            </div>
          )}
          <div className="rounded-lg bg-neutral-100 p-3 dark:bg-neutral-900">
            <p className="text-xs font-medium text-neutral-500">
              Manual setup key
            </p>
            <p className="mt-1 break-all font-mono text-sm">
              {manualSecret ?? "Unavailable"}
            </p>
          </div>
          <div>
            <label htmlFor="enroll-totp" className="block text-sm font-medium">
              6-digit confirmation code
            </label>
            <input
              id="enroll-totp"
              type="text"
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              value={code}
              onChange={(e) => setCode(e.target.value)}
              className="mt-1 w-full rounded-lg border border-neutral-300 px-3 py-2 text-sm tracking-widest dark:border-neutral-700 dark:bg-neutral-900"
              required
            />
          </div>
          <button
            type="submit"
            disabled={busy}
            className="w-full rounded-lg bg-neutral-900 px-4 py-2 text-sm font-medium text-white disabled:opacity-50 dark:bg-neutral-100 dark:text-neutral-900"
          >
            {busy ? "Confirming..." : "Confirm Authenticator"}
          </button>
        </form>
      )}
    </section>
  );
}
