import assert from "node:assert/strict";
import test from "node:test";
import { backendProxyPath } from "../lib/api.ts";

test("customer requests hit the canonical proxy route and preserve the query", () => {
  assert.equal(backendProxyPath("/cart/items/"), "/api/backend/cart/items");
  assert.equal(backendProxyPath("cart/items"), "/api/backend/cart/items");
  assert.equal(backendProxyPath("medicines/?search=a%2Fb"), "/api/backend/medicines?search=a%2Fb");
});
