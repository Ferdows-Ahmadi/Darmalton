import assert from "node:assert/strict";
import test from "node:test";
import { catalogueApiQuery } from "../lib/catalogue-context.ts";
import { productPackCount, productResultCount } from "../lib/locale.ts";
import { normalizeBackendPayload } from "../lib/normalize-backend-payload.ts";
import { retailPack, snapshotPack } from "../lib/storefront.ts";
import { orderStatus, prescriptionStatus } from "../lib/status.ts";
import { approvedCartAction } from "../lib/prescription-selection.ts";

test("product images retain only the size and complete content hash through the public asset proxy", () => {
  const id = "pack-id";
  const hash = "a12b".repeat(16);
  const path = `/api/v1/medicine-images/${id}/content`;
  const source = { thumbnail_url: `${path}/?size=thumbnail&v=${hash}&other=ignored`, detail_image_url: `${path}/?size=detail&v=invalid` };
  const normalized = normalizeBackendPayload(source);
  assert.equal(normalized.thumbnail_url, `/api/assets${path}?size=thumbnail&v=${hash}`);
  assert.equal(normalized.detail_image_url, `/api/assets${path}?size=detail`);
  const m = { retail: { strength: {en:"5 mg"}, pack: {en:"12 tablets"}, ...normalized } };
  assert.equal(retailPack(m, "en").image, normalized.thumbnail_url);
  assert.equal(retailPack(m, "en", "detail").image, normalized.detail_image_url);
});

test("order and authorization snapshots keep the exact ordered label, with historical fallbacks", () => {
  const source = {name_en:"Unit", name_fa:"دارو", name_ps:"درمل", strength_fa:"۲۵ م‌گ", pack_size_fa:"۶ تابلیت", dosage_form_fa:"تابلیت", thumbnail_url:"/stored-exact"};
  const old = {medicine_name:"Historical brand",strength:"25 mg",dosage_form:"Tablet"};
  assert.deepEqual(snapshotPack(source,"fa-AF",old),{name:"دارو", strength:"۲۵ م‌گ",form:"تابلیت",pack:"۶ تابلیت",image:"/stored-exact"});
  assert.equal(snapshotPack(source,"ps-AF",old).name, "درمل");
  assert.deepEqual(snapshotPack(null,"en",old),{name:"Historical brand",strength:"25 mg",form:"Tablet",pack:"",image:""});
});

test("curated links keep server ranking eligibility through filtering and pagination", () => {
  const query = new URLSearchParams(catalogueApiQuery(new URLSearchParams({curated:"true",page:"2"})));
  assert.equal(query.get("curated"), "true");
  assert.equal(query.get("page"), "2");
  assert.equal(query.get("family_listing"), "true");
});

test("customer counts distinguish pack quantities from unique lines and received from confirmed", () => {
  assert.equal(productResultCount(1, "en"), "1 product");
  assert.equal(productResultCount(0, "en"), "0 products");
  assert.equal(productResultCount(1, "fa-AF"), "۱ محصول");
  assert.equal(productPackCount(1, 2, "en"), "1 product · 2 packs");
  assert.equal(productPackCount(2, 2, "fa-AF"), "۲ قلم · ۲ بسته");
  assert.equal(orderStatus("PENDING","en"), "Order received");
  assert.notEqual(orderStatus("PENDING","fa-AF"), orderStatus("CONFIRMED","fa-AF"));
});

test("expiration and consumption override a historic approval in contextual cart actions", () => {
  const record = {id:"rx",status:"APPROVED",can_add_to_cart:true,authorized_medicines:[{medicine_id:"sku",max_quantity:2}]};
  for (const status of ["EXPIRED","USED"]) {
    assert.equal(approvedCartAction({...record,authorization_status:status},"sku"), null);
    assert.notEqual(prescriptionStatus(status,"fa-AF"),prescriptionStatus("APPROVED","fa-AF"));
  }
  assert.ok(approvedCartAction({...record,authorization_status:"APPROVED"},"sku"));
});
