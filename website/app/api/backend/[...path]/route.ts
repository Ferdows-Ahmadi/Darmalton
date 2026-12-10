import { accessCookie, refreshCookie } from "@/lib/session-cookies";
import { NextRequest, NextResponse } from "next/server";
import { normalizeBackendPayload } from "@/lib/normalize-backend-payload";

const apiBase = process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";
const forwardedProto = process.env.API_INTERNAL_FORWARDED_PROTO || "http";

type RouteContext = { params: Promise<{ path: string[] }> };

async function forward(request: NextRequest, context: RouteContext) {
  const { path } = await context.params;
  const target = new URL(`${apiBase}/${path.join("/")}/`);
  request.nextUrl.searchParams.forEach((value, key) => target.searchParams.append(key, value));
  const method = request.method;
  const body =
    method === "GET" || method === "HEAD" ? undefined : await request.arrayBuffer();
  let access = request.cookies.get(accessCookie)?.value;
  const headers: Record<string, string> = {
    Accept: "application/json",
    "X-Forwarded-Proto": forwardedProto
  };
  if (body?.byteLength) {
    headers["Content-Type"] =
      request.headers.get("content-type") || "application/json";
  }
  const owner = request.headers.get("X-Favorites-Owner");
  if (owner && path.join("/") === "accounts/favorites") headers["X-Favorites-Owner"] = owner;
  if (access) headers.Authorization = `Bearer ${access}`;

  let backend = await fetch(target, { method, headers, body, cache: "no-store" });
  let rotatedRefresh: string | undefined;

  if (backend.status === 401 && request.cookies.get(refreshCookie)?.value) {
    const refresh = request.cookies.get(refreshCookie)!.value;
    const refreshed = await fetch(`${apiBase}/auth/refresh/`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Forwarded-Proto": forwardedProto
      },
      body: JSON.stringify({ refresh }),
      cache: "no-store"
    });
    if (refreshed.ok) {
      const tokens = await refreshed.json();
      access = tokens.access;
      rotatedRefresh = tokens.refresh;
      headers.Authorization = `Bearer ${access}`;
      backend = await fetch(target, { method, headers, body, cache: "no-store" });
    }
  }

  const contentType = backend.headers.get("content-type") || "application/json";
  const rawPayload = await backend.arrayBuffer();
  let payload: BodyInit | null = rawPayload.byteLength ? rawPayload : null;
  if (rawPayload.byteLength && contentType.includes("application/json")) {
    const parsed = JSON.parse(new TextDecoder().decode(rawPayload));
    payload = JSON.stringify(normalizeBackendPayload(parsed));
  }
  const responseHeaders: Record<string, string> = {
    "Content-Type": contentType
  };
  const disposition = backend.headers.get("content-disposition");
  if (disposition) responseHeaders["Content-Disposition"] = disposition;
  for (const header of ["cache-control", "etag", "x-content-type-options"]) {
    const value = backend.headers.get(header);
    if (value) responseHeaders[header] = value;
  }
  const response = new NextResponse(payload, {
    status: backend.status,
    headers: responseHeaders
  });
  if (access && access !== request.cookies.get(accessCookie)?.value) {
    response.cookies.set(accessCookie, access, {
      httpOnly: true,
      sameSite: "lax",
      secure: process.env.NODE_ENV === "production",
      path: "/",
      maxAge: 15 * 60
    });
  }
  if (rotatedRefresh) {
    response.cookies.set(refreshCookie, rotatedRefresh, {
      httpOnly: true,
      sameSite: "lax",
      secure: process.env.NODE_ENV === "production",
      path: "/",
      maxAge: 7 * 24 * 60 * 60
    });
  }
  return response;
}

export const GET = forward;
export const POST = forward;
export const PATCH = forward;
export const PUT = forward;
export const DELETE = forward;
