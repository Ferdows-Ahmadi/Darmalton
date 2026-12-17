const guardedAssetPath =
  /^\/api\/v1\/(?:medicine-images\/[^/]+\/content|cms\/(?:banners|pages|health-articles)\/[^/]+\/image|cms\/banners\/[^/]+\/mobile-image)\/?$/;

export function medicineImageQuery(params: URLSearchParams) {
  const size = params.get("size");
  if (size !== "thumbnail" && size !== "detail") return "";
  const hash = params.get("v");
  return `?size=${size}${hash && /^[0-9a-f]{64}$/.test(hash) ? `&v=${hash}` : ""}`;
}

export function proxiedAssetUrl(value: string) {
  try {
    const url = new URL(value, "https://asset-path.invalid");
    if (guardedAssetPath.test(url.pathname)) {
      const version = url.searchParams.get("v");
      const variant = url.pathname.includes("/medicine-images/")
        ? medicineImageQuery(url.searchParams)
        : version && /^\d{14,18}$/.test(version) ? "?v=" + version : "";
      return `/api/assets${url.pathname.replace(/\/$/, "")}${variant}`;
    }
    if (
      url.pathname.startsWith("/media/") ||
      url.pathname.startsWith("/static/")
    ) {
      return `/api/assets${url.pathname}`;
    }
  } catch {
    if (guardedAssetPath.test(value)) {
      return `/api/assets${value.replace(/\/$/, "")}`;
    }
    if (value.startsWith("/media/") || value.startsWith("/static/")) {
      return `/api/assets${value}`;
    }
  }
  return value;
}

export function normalizeBackendPayload<T>(value: T): T {
  if (Array.isArray(value)) {
    return value.map(normalizeBackendPayload) as T;
  }
  if (value && typeof value === "object") {
    return Object.fromEntries(
      Object.entries(value).map(([key, item]) => [
        key,
        ["image_url", "thumbnail_url", "detail_image_url", "mobile_image_url"].includes(key) && typeof item === "string"
          ? proxiedAssetUrl(item)
          : normalizeBackendPayload(item)
      ])
    ) as T;
  }
  return value;
}
