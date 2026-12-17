import assert from "node:assert/strict";
import test from "node:test";
import { ingressHeaders, validBrowserWrite, proxyAllowed, privateHeaders } from "../lib/request-policy.ts";

const site = "https://pharmacy.example.test";
function mutation(origin) {
  return new Request(site + "/api/auth/login", {
    method: "POST",
    headers: { ...(origin ? {origin} : {}), host: "pharmacy.example.test", "x-forwarded-host": "invalid.test" }
  });
}

test("cookie-authenticated writes require an exact configured origin", () => {
  assert.equal(validBrowserWrite(mutation(site), site), true);
  for (const origin of [undefined, "null", site + ".evil.test", "http://pharmacy.example.test", "https://invalid.test"]) {
    assert.equal(validBrowserWrite(mutation(origin), site), false);
  }
  assert.equal(validBrowserWrite(new Request(site), site), true);
  assert.equal(privateHeaders()["Cache-Control"], "private, no-store");
});

test("only the authorized ingress can identify the immediate client", () => {
  const key = "X-Forwarded-For";
  const headers = new Headers({[key]: "192.0.2.99, 2001:db8::1", "X-Forwarded-Host":"other.test"});
  assert.equal(ingressHeaders(headers, false)[key], undefined);
  assert.equal(ingressHeaders(headers, true)[key], "2001:db8::1");
  assert.equal(ingressHeaders(headers, true)["X-Forwarded-Host"], undefined);
  headers.set(key, "192.0.2.99, unknown");
  assert.equal(ingressHeaders(headers, true)[key], undefined);
});

test("generic proxy cannot return token issuer responses or reinterpret encoded segments", () => {
  for (const action of ["refresh","google","login","register","logout"]) {
    assert.equal(proxyAllowed(["auth",action]), false);
  }
  for (const segment of ["", "..", "a/b", "%2e", ".", "x?y", "a\\b", "a#b"]) {
    assert.equal(proxyAllowed(["catalog",segment]), false);
  }
  assert.equal(proxyAllowed(["auth","staff","enroll"]), true);
  assert.equal(proxyAllowed(["auth","me"]), true);
  assert.equal(proxyAllowed(["auth","email","request"]), true);
  assert.equal(proxyAllowed(["orders","checkout"]), true);
});
