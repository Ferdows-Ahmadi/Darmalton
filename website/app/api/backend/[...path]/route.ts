import { closedStorefrontWrite } from "@/lib/storefront-policy";
import { ingressHeaders, privateHeaders, proxyAllowed, validBrowserWrite } from "@/lib/request-policy";
import { accessCookie, refreshCookie } from "@/lib/session-cookies";
import { NextRequest, NextResponse } from "next/server";
import { normalizeBackendPayload } from "@/lib/normalize-backend-payload";

const apiBase = process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";

type RouteContext = { params: Promise<{ path: string[] }> };

async function forward(request: NextRequest, context: RouteContext) {
  const { path } = await context.params;
  if (!proxyAllowed(path)) return new NextResponse(null, { status: 404, headers: privateHeaders() });
  if (!validBrowserWrite(request)) return new NextResponse(null, { status: 403, headers: privateHeaders() });
  if (closedStorefrontWrite(path, request.method)) {
    return NextResponse.json({ error: { code: "ordering_unavailable" } }, { status: 403, headers: privateHeaders() });
  }
  const target = new URL(`${apiBase}/${path.map(encodeURIComponent).join("/")}/`);
  request.nextUrl.searchParams.forEach((value, key) => target.searchParams.append(key, value));
  const method = request.method;
  const body =
    method === "GET" || method === "HEAD" ? undefined : await request.arrayBuffer();
  let access = request.cookies.get(accessCookie)?.value;
  const headers: Record<string, string> = {
    Accept: "application/json",
    ...ingressHeaders(request.headers)
  };
  if (body?.byteLength) {
    headers["Content-Type"] =
      request.headers.get("content-type") || "application/json";
  }
  const owner = request.headers.get("X-Favorites-Owner");
  if (owner && path.join("/") === "accounts/favorites") headers["X-Favorites-Owner"] = owner;
  if (access) headers.Authorization = `Bearer ${access}`;

  let backend = await fetch(target, { method, headers, body, redirect: "error", cache: "no-store" });
  let rotatedRefresh: string | undefined;

  if (backend.status === 401 && request.cookies.get(refreshCookie)?.value) {
    const refresh = request.cookies.get(refreshCookie)!.value;
    const refreshed = await fetch(`${apiBase}/auth/refresh/`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...ingressHeaders(request.headers)
      },
      redirect: "error",
      body: JSON.stringify({ refresh }),
      cache: "no-store"
    });
    if (refreshed.ok) {
      const tokens = await refreshed.json();
      access = tokens.access;
      rotatedRefresh = tokens.refresh;
      headers.Authorization = `Bearer ${access}`;
      backend = await fetch(target, { method, headers, body, redirect: "error", cache: "no-store" });
    }
  }

  const contentType = backend.headers.get("content-type") || "application/json";
  const binary = path[0] === "staff" && path[1] === "downloads" && backend.ok;
  const rawPayload = binary ? new ArrayBuffer(0) : await backend.arrayBuffer();
  let payload: BodyInit | null = binary ? backend.body : rawPayload.byteLength ? rawPayload : null;
  if (rawPayload.byteLength && contentType.includes("application/json")) {
    const parsed = JSON.parse(new TextDecoder().decode(rawPayload));
    payload = JSON.stringify(normalizeBackendPayload(parsed));
  }
  const responseHeaders: Record<string, string> = {
    ...privateHeaders(),
    "Content-Type": contentType
  };
  const disposition = backend.headers.get("content-disposition");
  if (disposition) responseHeaders["Content-Disposition"] = disposition;
  for (const header of ["content-security-policy", "retry-after", "x-request-id"]) {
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
