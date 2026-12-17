// Only public, deliberately localized pages are eligible for indexing.
export const publicRoutes = ["/", "/app", "/shop", "/categories", "/manufacturers", "/about", "/contact", "/help"];
export const languages = ["fa-AF", "ps-AF", "en"] as const;
export const medicineId = /^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i;
export function indexablePath(path: string) {
  return publicRoutes.includes(path) ||
    (path.startsWith("/medicines/") && medicineId.test(path.slice("/medicines/".length)));
}

export function pagePolicy(nonce: string, dev: boolean) {
  const google = "https://accounts.google.com";
  return [
    "default-src 'self'",
    `script-src 'self' 'nonce-${nonce}' ${google}${dev ? " 'unsafe-eval'" : ""}`,
    `style-src 'self' 'unsafe-inline' ${google}`,
    "img-src 'self' data: blob: https://*.googleusercontent.com https://tile.openstreetmap.org",
    "font-src 'self'",
    `connect-src 'self' ${google}${dev ? " ws: wss:" : ""}`,
    `frame-src ${google}`,
    "object-src 'none'",
    "base-uri 'none'",
    "frame-ancestors 'none'",
    "form-action 'self'"
  ].join("; ");
}
