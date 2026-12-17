import assert from "node:assert/strict";
import test from "node:test";

import {
  groupMedicineFamilies,
  localizedPackSize,
  localizedStrength,
  shopperHealthNeeds
} from "../lib/storefront.ts";

function medicine(id, strength) {
  return { id, sku: id, family_code: "family-example", strength };
}

test("source packaging preserves nested quantities, unknown labels and English text", () => {
  const bottle = "100 TABLET in 1 BOTTLE";
  assert.equal(localizedPackSize(bottle, "fa-AF"), "100 قرص در 1 بوتل");
  assert.equal(localizedPackSize(bottle, "ps-AF"), "100 ګولۍ په 1 بوتل کې");
  assert.equal(localizedPackSize("1 POUCH in 1 CARTON / 2 AMPULES in 1 POUCH", "fa-AF"), "1 پاکت در 1 کارتن / 2 امپول در 1 پاکت");
  assert.equal(localizedPackSize("120 Vegetable Cap(s)", "fa-AF"), "120 کپسول گیاهی");
  assert.equal(localizedPackSize("12 BAG in 1 CASE / 250 mL in 1 BAG", "fa-AF"), "12 کیسه در 1 جعبهٔ حمل / 250 mL در 1 کیسه");
  assert.equal(localizedPackSize("14 administration cards / carton", "ps-AF"), "14 د درملو د استعمال کارت / کارتن");
  const nested = "2 BOTTLE, PLASTIC in 1 CARTON / 24 TABLET, FILM COATED in 1 BOTTLE, PLASTIC";
  assert.equal(localizedPackSize(nested, "fa-AF"), "2 بوتل, پلاستیکی در 1 کارتن / 24 قرص, با روکش نازک در 1 بوتل, پلاستیکی");
  for (const source of [nested, "2 ampoules × 3 mL", "16 Fluid Ounce(s)", "60 Organic Vegan Capsule(s)",
    "30 Gummy(ies)", "60 V-Cap(s)", "1 VIAL, SINGLE-DOSE in 1 CARTON / 2.5 mL in 1 VIAL, SINGLE-DOSE",
    "3 PATCH in 1 BAG / 0.25 g in 1 PATCH", "2 proprietary-ABC sleeves"]) {
    assert.equal(localizedPackSize(source, "en"), source);
    for (const language of ["fa-AF", "ps-AF"]) {
      const displayed = localizedPackSize(source, language);
      assert.deepEqual(displayed.match(/\d+(?:\.\d+)?/g), source.match(/\d+(?:\.\d+)?/g));
      assert.doesNotMatch(displayed, /\b(?:tablet|vial|bag|patch|single-dose|capsule|in|fluid ounce|ampoule)s?\b|\((?:s|ies)\)/i);
    }
  }
  assert.equal(localizedPackSize("2 proprietary-ABC sleeves", "fa-AF"), "2 proprietary-ABC sleeves");
});

test("strength displays localize known generic names and serving units without changing concentrations", () => {
  const known = { generic_name: "Iron", generic_name_dari: "آهن", strength: "Iron 5 mg / 0.5 Teaspoon(s)" };
  assert.equal(localizedStrength(known, "fa-AF"), "آهن 5 mg / 0.5 قاشق چای‌خوری");
  assert.equal(localizedStrength(known, "en"), known.strength);
  assert.equal(localizedStrength({ strength: "50 mg per tablet" }, "fa-AF"), "50 mg در هر قرص");
  assert.equal(localizedStrength({ strength: "Compound X 4.5 meq / 1 Capsule(s)" }, "fa-AF"), "Compound X 4.5 meq / 1 کپسول");
  assert.equal(localizedStrength({ strength: "2.5 mg/1 + 10 mg/1" }, "ps-AF"), "2.5 mg/1 + 10 mg/1");
});

test("family cards consistently use the lowest eligible SKU and keep its own fields", () => {
  const first = medicine("MED-1", "5 mg");
  const second = { ...medicine("MED-2", "10 mg"), pack_size: "24 tablets", price: "75", in_stock: false, prescription_required: true, image_url: "/large.png" };
  for (const rows of [[first, second], [second, first, second]]) {
    assert.deepEqual(groupMedicineFamilies(rows).map(family => family.medicine), [first]);
  }
  // A filtered or promotional listing may only qualify the second SKU.
  assert.deepEqual(groupMedicineFamilies([second]).map(family => family.medicine), [second]);
  const singleton = { ...first, family_code: "" };
  const named = { ...second, family_code: "sku-MED-1" };
  assert.equal(groupMedicineFamilies([singleton, named]).length, 2);
});

test("shopper health needs localize, deduplicate, and hide raw internal labels", () => {
  const categories = [
    { id: "1", slug: "antibiotic", name: "Antibiotic" },
    { id: "2", slug: "antibacterial", name: "Antibacterial" },
    { id: "3", slug: "brain-improve", name: "brain improve" },
    { id: "4", slug: "pain-relief", name: "Pain Relief" }
  ];

  const dari = shopperHealthNeeds(categories, "fa-AF");
  assert.deepEqual(dari.map((need) => need.key), ["antibiotics", "pain-relief"]);
  assert.deepEqual(dari.map((need) => need.label), ["آنتی‌بیوتیک‌ها", "تسکین درد"]);
});
