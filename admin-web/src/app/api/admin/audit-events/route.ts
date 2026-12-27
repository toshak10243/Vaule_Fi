import { NextResponse, type NextRequest } from "next/server";
import { ADMIN_SESSION_COOKIE } from "@/lib/admin-session";
import { ADMIN_AUTH_ROUTES } from "@/lib/admin-auth";

const BACKEND_URL = process.env.VALUFI_API_BASE_URL ?? "http://127.0.0.1:8081";

export async function GET(req: NextRequest) {
  const token = req.cookies.get(ADMIN_SESSION_COOKIE)?.value;
  if (!token) {
    return NextResponse.json(
      { error: { message: "Admin authentication required." } },
      { status: 401 },
    );
  }

  const params = new URLSearchParams();
  for (const key of [
    "action",
    "outcome",
    "admin_user_id",
    "limit",
    "offset",
  ] as const) {
    const value = req.nextUrl.searchParams.get(key);
    if (value) params.set(key, value);
  }
  const qs = params.toString();
  const target = `${BACKEND_URL}${ADMIN_AUTH_ROUTES.auditEvents}${qs ? `?${qs}` : ""}`;

  const res = await fetch(target, {
    method: "GET",
    headers: { Authorization: `Bearer ${token}` },
    cache: "no-store",
  });
  const payload = await res.json();
  return NextResponse.json(payload, { status: res.status });
}
