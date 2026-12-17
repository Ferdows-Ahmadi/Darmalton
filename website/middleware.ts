import { refreshCookie } from "@/lib/session-cookies";
import { NextRequest, NextResponse } from "next/server";

import { staffLoginPath } from "@/lib/auth-navigation";
import { indexablePath, languages, pagePolicy } from "@/lib/page-policy";

export function middleware(request: NextRequest) {
  const { pathname, search, searchParams } = request.nextUrl;
  // Older website containers can have a read-only mobile release directory
  // mounted under public/. It must not serve builds on the customer domain.
  if (pathname === "/downloads" || pathname.startsWith("/downloads/")) {
    return new NextResponse(null, {
      status: 404,
      headers: { "Cache-Control": "private, no-store", "X-Robots-Tag": "noindex" }
    });
  }
  const staff = pathname === "/staff" || pathname.startsWith("/staff/");
  const indexable = indexablePath(pathname);
  const nonce = btoa(crypto.randomUUID());
  const policy = pagePolicy(nonce, process.env.NODE_ENV !== "production");
  const headers = new Headers(request.headers);
  headers.set("Content-Security-Policy", policy);
  headers.set("x-nonce", nonce);
  headers.delete("x-page-language");
  if (indexable) {
    const lang = languages.find(code => code === searchParams.get("lang"));
    if (lang) headers.set("x-page-language", lang);
  }
  const response = staff && pathname !== "/staff/login" && !request.cookies.has(refreshCookie)
    ? NextResponse.redirect(new URL(staffLoginPath(pathname + search), process.env.DARMALTON_SITE_ORIGIN || request.url))
    : NextResponse.next({ request: { headers } });
  response.headers.set("Content-Security-Policy", policy);
  response.headers.set("Cache-Control", "private, no-store");
  if (!indexable || searchParams.has("search")) {
    response.headers.set("X-Robots-Tag", "noindex, nofollow, noarchive");
    response.headers.set("Referrer-Policy", "no-referrer");
  }
  return response;
}

export const config = {
  matcher: ["/downloads/:path*", "/((?!api/|_next/|favicon.ico|robots.txt|sitemap.xml|.*\\.[a-zA-Z0-9]+$).*)"]
};
