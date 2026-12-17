import test from "node:test";
import assert from "node:assert/strict";
import {
  closedStorefrontWrite,
  isOrderingOpen,
} from "../lib/storefront-policy.ts";

test("closed build blocks commerce, reorder, uploads, authorizations and support before forwarding", () => {
  delete process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN;
  assert.equal(isOrderingOpen(), false);
  for (const path of [
    "orders",
    "orders/quote",
    "payments/id/checkout",
    "orders/id/reorder",
    "cart/items",
    "cart/items/id",
    "prescriptions",
    "prescriptions/id/clarify",
    "prescriptions/id/add-authorized-to-cart",
    "prescriptions/id/add-selected-to-cart",
    "support/conversations",
    "support/conversations/id/messages",
  ]) {
    assert.equal(closedStorefrontWrite(path.split("/"), "POST"), true, path);
    assert.equal(closedStorefrontWrite(path.split("/"), "GET"), false, path);
  }
  assert.equal(closedStorefrontWrite(["cart", "items", "id"], "PATCH"), true);
});

test("closed build preserves cancellations, removal, account management and staff routing", () => {
  process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN = "1";
  for (const path of [
    "orders/id/cancel",
    "prescriptions/id/cancel",
    "accounts/favorites",
    "addresses",
    "auth/email/request",
    "staff/orders/id/cancel",
    "staff/support/conversations/id/messages",
    "notifications/read-all",
  ])
    assert.equal(closedStorefrontWrite(path.split("/"), "POST"), false, path);
  assert.equal(closedStorefrontWrite(["cart", "items", "id"], "DELETE"), false);
  assert.equal(isOrderingOpen(), false);
});

test("only explicit open mode passes through for isolated business-rule tests", () => {
  process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN = "true";
  assert.equal(closedStorefrontWrite(["orders"], "POST"), false);
  delete process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN;
});
