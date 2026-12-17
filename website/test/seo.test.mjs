import assert from "node:assert/strict";
import test from "node:test";

import { indexablePath, pagePolicy, publicRoutes } from "../lib/page-policy.ts";
import { localizedUrls, publicProduct, safeJsonLd, siteOrigin } from "../lib/seo.ts";

const id = "22222222-2222-2222-2222-222222222222";

test("index boundaries exclude private pages and malformed pack identifiers", () => {
  for (const route of publicRoutes) assert.equal(indexablePath(route), true);
  assert.equal(indexablePath("/medicines/" + id), true);
  for (const route of ["/medicines/not-an-id", "/account", "/orders/" + id, "/staff/login", "/notifications", "/prescriptions", "/api/backend/auth/me"]) {
    assert.equal(indexablePath(route), false);
  }
  assert.throws(() => localizedUrls("//other.example.test/cart"));
  assert.throws(() => localizedUrls("/shop?search=private"));
  assert.throws(() => siteOrigin("http://public.example.test"));
  assert.equal(localizedUrls("/shop")["ps-AF"], siteOrigin() + "/shop?lang=ps-AF");
});

test("schema output includes only exact classified pack identity", () => {
  const pack = { id, sku: "SYNTHETIC", brand_name: "Example </script>", dosage_form: {name: "Form"}, manufacturer: {name: "Example"},
    strength: "Test", pack_size: "Example", dispensing_status: "prescription", prescription_required: true,
    price: "321.00", in_stock: true, patient_name: "PRIVATE", image_url: "private.png" };
  const product = publicProduct(pack, "en");
  assert.equal(product.sku, pack.sku);
  assert.equal(product.url, siteOrigin() + "/medicines/" + id + "?lang=en");
  assert.doesNotMatch(safeJsonLd(product), /<|PRIVATE|private|price|stock|offers|321\.00/);
  assert.deepEqual(JSON.parse(safeJsonLd(product)), product);
  for (const change of [{ dispensing_status: "unverified" }, { manufacturer: null }, { sku: "DEMO-1" }, {prescription_required:false}, {pack_size:""}]) {
    assert.equal(publicProduct({ ...pack, ...change }, "fa-AF"), null);
  }
});

test("production CSP allows framework nonce and denies embedding and plugins", () => {
  const policy = pagePolicy("example", false);
  assert.match(policy, /'nonce-example'/);
  assert.doesNotMatch(policy.split(";").find(part => part.includes("script-src")), /unsafe-inline|unsafe-eval/);
  assert.match(policy, /frame-ancestors 'none'/);
  assert.match(policy, /object-src 'none'/);
});
