import { NextRequest, NextResponse } from "next/server";

function safeAdminPath(value: string | null) {
  return value?.startsWith("/admin/") && !value.startsWith("//")
    ? value
    : "/admin/";
}

export function GET(request: NextRequest) {
  const configuredOrigin = process.env.DJANGO_ADMIN_ORIGIN?.trim();
  if (!configuredOrigin && process.env.NODE_ENV === "production") {
    return new NextResponse(null, { status: 404 });
  }
  const origin = new URL(configuredOrigin || request.url);
  if (!configuredOrigin) origin.port = process.env.DJANGO_ADMIN_PORT?.trim() || "8000";
  const target = new URL(safeAdminPath(request.nextUrl.searchParams.get("path")), origin);
  if (target.origin !== origin.origin || !target.pathname.startsWith("/admin/")) {
    return new NextResponse(null, { status: 404 });
  }
  target.search = "";
  target.hash = "";
  return NextResponse.redirect(target);
}
