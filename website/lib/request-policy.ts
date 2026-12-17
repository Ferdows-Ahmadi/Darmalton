// This client has one ingress. It may append an address to an untrusted chain.
// Never accept a forwarded scheme, host or client address on a direct connection.
import { isIP } from "node:net";

export function ingressHeaders(headers: Headers, trusted = process.env.DARMALTON_TRUST_WEB_PROXY === "1") {
  const result: Record<string, string> = {
    "X-Forwarded-Proto": process.env.API_INTERNAL_FORWARDED_PROTO === "https" ? "https" : "http"
  };
  if (trusted) {
    const client = headers.get("x-forwarded-for")?.split(",").at(-1)?.trim();
    if (client && isIP(client)) result["X-Forwarded-For"] = client;
  }
  return result;
}

export function validBrowserWrite(request: Request, site = process.env.DARMALTON_SITE_ORIGIN) {
  if (["GET", "HEAD"].includes(request.method)) return true;
  const source = request.headers.get("origin");
  if (!source) return false;
  try {
    const origin = new URL(source);
    if (origin.origin !== source) return false;
    if (site) {
      const configured = new URL(site);
      if (configured.origin === source && configured.protocol === "https:") return true;
    }
    // Local testing may address Next via localhost or a LAN address in development.
    return (!site || new URL(site).origin === source) &&
      (process.env.NODE_ENV !== "production" || ["127.0.0.1", "[::1]", "localhost"].includes(origin.hostname)) &&
      origin.host === request.headers.get("host") && ["http:", "https:"].includes(origin.protocol);
  } catch {
    return false;
  }
}

export function validSegments(segments: string[]) {
  return segments.length > 0 && segments.every(segment =>
    !!segment && ![".", ".."].includes(segment) &&
    !/[\\/%?#]/.test(segment) &&
    Array.from(segment).every(char => char.charCodeAt(0) > 31)
  );
}

export function proxyAllowed(segments: string[]) {
  if (!validSegments(segments)) return false;
  if (segments[0] !== "auth") return true;
  // Cookie creation, refresh and logout belong exclusively to server routes.
  return ["me", "staff", "email"].includes(segments[1]);
}

export function privateHeaders() {
  return {
    "Cache-Control": "private, no-store",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Robots-Tag": "noindex, nofollow, noarchive",
  };
}
