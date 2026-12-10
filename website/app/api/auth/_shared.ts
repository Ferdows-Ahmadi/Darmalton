import { accessCookie, refreshCookie } from "@/lib/session-cookies";
import { NextRequest, NextResponse } from "next/server";

const apiBase = process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";
const forwardedProto = process.env.API_INTERNAL_FORWARDED_PROTO || "http";

export async function authRequest(request: NextRequest, endpoint: string) {
  const body = await request.text();
  const backend = await fetch(`${apiBase}/auth/${endpoint}/`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Forwarded-Proto": forwardedProto
    },
    body,
    cache: "no-store"
  });
  const payload = await backend.json().catch(() => ({}));
  const response = NextResponse.json(
    backend.ok ? { user: payload.user, verification_required: payload.verification_required } : payload,
    { status: backend.status }
  );
  if (backend.ok && payload.access && payload.refresh) {
    const secure = process.env.NODE_ENV === "production";
    response.cookies.set(accessCookie, payload.access, {
      httpOnly: true,
      sameSite: "lax",
      secure,
      path: "/",
      maxAge: 15 * 60
    });
    response.cookies.set(refreshCookie, payload.refresh, {
      httpOnly: true,
      sameSite: "lax",
      secure,
      path: "/",
      maxAge: 7 * 24 * 60 * 60
    });
  }
  return response;
}
