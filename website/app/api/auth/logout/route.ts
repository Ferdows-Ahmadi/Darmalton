import { accessCookie, refreshCookie } from "@/lib/session-cookies";
import { NextResponse } from "next/server";

export function POST() {
  const response = NextResponse.json({ ok: true });
  response.cookies.delete(accessCookie);
  response.cookies.delete(refreshCookie);
  return response;
}
