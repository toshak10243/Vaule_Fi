import { NextResponse, type NextRequest } from "next/server";
import { isAllowedOrigin } from "@/lib/admin-session";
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
  const res = await fetch(`${BACKEND_URL}${ADMIN_AUTH_ROUTES.mfaConfirm}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const payload = await res.json();
  return NextResponse.json(payload, { status: res.status });
}
