import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { ingressHeaders } from "../lib/request-policy.ts";

const sources = await Promise.all(
  [
    "../lib/server-api.ts",
    "../app/api/auth/_shared.ts",
    "../app/api/backend/[...path]/route.ts",
    "../app/api/assets/[...path]/route.ts",
    "../app/api/auth/logout/route.ts"
  ].map((path) => readFile(new URL(path, import.meta.url), "utf8"))
);

test("all internal backend requests preserve the trusted HTTPS scheme", () => {
  const existing = process.env.API_INTERNAL_FORWARDED_PROTO;
  try {
    process.env.API_INTERNAL_FORWARDED_PROTO = "https";
    const headers = new Headers({ "X-Forwarded-Proto": "http" });
    assert.equal(ingressHeaders(headers)["X-Forwarded-Proto"], "https");
    assert.match(sources[0], /ingressHeaders\(await headers\(\)\)/);
    assert.match(sources[0], /cache: "no-store"/);
    assert.doesNotMatch(sources[0], /revalidate:/);
    for (const source of sources.slice(1)) assert.match(source, /ingressHeaders\(request\.headers\)/);
    assert.equal(sources[2].match(/ingressHeaders\(request\.headers\)/g).length, 2);
  } finally {
    if (existing === undefined) delete process.env.API_INTERNAL_FORWARDED_PROTO;
    else process.env.API_INTERNAL_FORWARDED_PROTO = existing;
  }
});

test("the asset proxy does not pin temporary image fallbacks in the server cache", () => {
  assert.match(sources[3], /cache: "no-store"/);
  assert.doesNotMatch(sources[3], /cache: "force-cache"/);
});
