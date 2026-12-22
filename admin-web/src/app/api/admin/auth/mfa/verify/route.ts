import { NextResponse, type NextRequest } from "next/server";
import {
  ADMIN_SESSION_COOKIE,
  buildSessionCookieOptions,
  isAllowedOrigin,
} from "@/lib/admin-session";
import { ADMIN_AUTH_ROUTES } from "@/lib/admin-auth";

const BACKEND_URL = process.env.VALUFI_API_BASE_URL ?? "http://127.0.0.1:8081";
const ALLOWED_ORIGINS = (
  process.env.VALUFI_ALLOWED_ORIGINS ?? "http://localhost:3000"
)
  .split(",")
  .map((s) => s.trim())
  .filter(Boolean);

export async function POST(req: NextRequest) {
  const origin = req.headers.get("origin");
  if (origin && !isAllowedOrigin(origin, ALLOWED_ORIGINS)) {
    return NextResponse.json(
      { error: { message: "Forbidden origin." } },
      { status: 403 },
    );
  }

  const body = await req.json();
  const res = await fetch(`${BACKEND_URL}${ADMIN_AUTH_ROUTES.mfaVerify}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const payload = (await res.json()) as {
    data?: { session_token?: string };
    error?: unknown;
  };
  if (!res.ok || !payload.data?.session_token) {
    return NextResponse.json(
      payload.error
        ? { error: payload.error }
        : { error: { message: "MFA failed." } },
      { status: res.status || 401 },
    );
  }

  // Never expose session_token to client-side JS; set it strictly as an HttpOnly cookie.
  const out = NextResponse.json(
    { data: { authenticated: true } },
    { status: 200 },
  );
  const isHttps = req.nextUrl.protocol === "https:";
  out.cookies.set(
    ADMIN_SESSION_COOKIE,
    payload.data.session_token,
    buildSessionCookieOptions(isHttps),
  );
  return out;
}
