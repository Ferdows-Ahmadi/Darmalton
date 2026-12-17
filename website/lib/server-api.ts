import { headers } from "next/headers";
import { ingressHeaders } from "./request-policy";
import { normalizeBackendPayload } from "./normalize-backend-payload";

const apiBase = process.env.API_INTERNAL_URL || "http://localhost:8000/api/v1";

export class PublicApiError extends Error {
  constructor(readonly status: number, readonly retryAfter = 0) {
    super("Backend returned " + status);
  }
}

function retrySeconds(value: string | null) {
  if (!value) return 0;
  const seconds = /^\d+$/.test(value)
    ? Number(value)
    : Math.ceil((Date.parse(value) - Date.now()) / 1000);
  return Number.isSafeInteger(seconds) && seconds > 0 ? seconds : 0;
}

export async function publicApi<T>(path: string): Promise<T> {
  const requestHeaders = ingressHeaders(await headers());
  const signal = AbortSignal.timeout(8000);
  let data: T;
  try {
    const response = await fetch(`${apiBase}/${path.replace(/^\/+/, "")}`, {
      headers: requestHeaders,
      signal,
      // Search terms and per-client attribution must stay outside shared fetch caches.
      cache: "no-store"
    });
    if (!response.ok) {
      throw new PublicApiError(response.status, retrySeconds(response.headers.get("retry-after")));
    }
    data = await response.json() as T;
  } catch (error) {
    // Bound both the wait for headers and the body. Never retry a throttled client in a loop.
    if (signal.aborted) throw new PublicApiError(504);
    if (error instanceof TypeError || error instanceof SyntaxError) throw new PublicApiError(502);
    throw error;
  }
  return normalizeBackendPayload(data);
}
