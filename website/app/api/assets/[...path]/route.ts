import { ingressHeaders, validSegments } from "@/lib/request-policy";
import { NextResponse } from "next/server";
import { medicineImageQuery } from "@/lib/normalize-backend-payload";

const apiBase =
  process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";
const backendOrigin = new URL(apiBase).origin;

type RouteContext = { params: Promise<{ path: string[] }> };

export async function GET(request: Request, context: RouteContext) {
  const { path } = await context.params;
  const isStoredAsset =
    path.length >= 2 && ["media", "static"].includes(path[0]);
  const isMedicineContent =
    path.length === 6 &&
    path[0] === "api" &&
    path[1] === "v1" &&
    path[2] === "medicine-images" &&
    path[4] === "content" &&
    path[5] === "";
  const normalizedPath =
    path.at(-1) === "" ? path.slice(0, -1) : path;
  const isNormalizedMedicineContent =
    normalizedPath.length === 5 &&
    normalizedPath[0] === "api" &&
    normalizedPath[1] === "v1" &&
    normalizedPath[2] === "medicine-images" &&
    normalizedPath[4] === "content";
  const isCmsImage =
    normalizedPath.length === 6 &&
    normalizedPath[0] === "api" &&
    normalizedPath[1] === "v1" &&
    normalizedPath[2] === "cms" &&
    ((["banners", "pages", "health-articles"].includes(normalizedPath[3]) && normalizedPath[5] === "image") ||
      (normalizedPath[3] === "banners" && normalizedPath[5] === "mobile-image"));

  if (
    !validSegments(normalizedPath) ||
    (!isStoredAsset &&
      !isMedicineContent &&
      !isNormalizedMedicineContent &&
      !isCmsImage)
  ) {
    return new NextResponse(null, { status: 404 });
  }

  const backendPath = normalizedPath.map(encodeURIComponent).join("/") +
    (isStoredAsset ? "" : "/");
  const derivative = isNormalizedMedicineContent ? medicineImageQuery(new URL(request.url).searchParams) : "";
  const backend = await fetch(`${backendOrigin}/${backendPath}${derivative}`, {
    headers: ingressHeaders(request.headers),
    redirect: "error",
    // The backend response carries the public browser cache policy. Avoid
    // persisting a temporary fallback response in Next's server data cache,
    // because an image uploaded or restored at the same guarded URL must be
    // visible without rebuilding the storefront.
    cache: "no-store"
  });
  if (!backend.ok || !backend.body) {
    return new NextResponse(null, { status: backend.status });
  }
  const type = backend.headers.get("content-type")?.split(";")[0].trim().toLowerCase();
  if (!type || !["image/jpeg", "image/webp", "image/png", "image/avif", "image/gif", "image/svg+xml"].includes(type)) {
    return new NextResponse(null, { status: 415 });
  }
  return new NextResponse(backend.body, {
    status: backend.status,
    headers: {
      "Content-Type": type,
      "X-Content-Type-Options": "nosniff",
      // Django serves a neutral SVG when a pack photo is temporarily absent.
      "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox",
      "Cache-Control": isCmsImage || type === "image/svg+xml" ? "no-store" : "public, max-age=3600, stale-while-revalidate=86400",
      ETag: backend.headers.get("etag") || ""
    }
  });
}
