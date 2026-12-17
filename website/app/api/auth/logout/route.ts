import { accessCookie, refreshCookie } from "@/lib/session-cookies";
import { ingressHeaders, privateHeaders, validBrowserWrite } from "@/lib/request-policy";
import { NextRequest, NextResponse } from "next/server";

const apiBase = process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";

export async function POST(request: NextRequest) {
  if (!validBrowserWrite(request)) return new NextResponse(null, { status: 403, headers: privateHeaders() });
  const access = request.cookies.get(accessCookie)?.value;
  const refresh = request.cookies.get(refreshCookie)?.value;
  let revoked = !refresh;
  if (refresh) {
    const send = (endpoint: "refresh" | "logout", token: string, bearer?: string) =>
      fetch(`${apiBase}/auth/${endpoint}/`, {
        method: "POST",
        headers: {
          ...ingressHeaders(request.headers),
          "Content-Type": "application/json",
          ...(bearer ? { Authorization: `Bearer ${bearer}` } : {})
        },
        body: JSON.stringify({ refresh: token }),
        redirect: "error", cache: "no-store", signal: AbortSignal.timeout(5000)
      });
    try {
      let result = access ? await send("logout", refresh, access) : null;
      if (!result || result.status === 401) {
        const rotated = await send("refresh", refresh);
        if (rotated.ok) {
          const tokens = await rotated.json();
          result = await send("logout", tokens.refresh || refresh, tokens.access);
        }
      }
      revoked = !!result?.ok;
    } catch {
      // Always clear local credentials even when the issuer is unreachable.
    }
  }
  const response = NextResponse.json({ ok: true, revoked }, { headers: privateHeaders() });
  response.cookies.delete(accessCookie);
  response.cookies.delete(refreshCookie);
  return response;
}
