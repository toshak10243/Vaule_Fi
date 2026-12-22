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
  const res = await fetch(`${BACKEND_URL}${ADMIN_AUTH_ROUTES.me}`, {
    method: "GET",
    headers: { Authorization: `Bearer ${token}` },
    cache: "no-store",
  });
  const payload = await res.json();
  return NextResponse.json(payload, { status: res.status });
}
