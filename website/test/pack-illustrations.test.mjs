import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import test from "node:test";
import { packIllustration } from "../lib/pack-illustration.ts";

const medicine = {
  sku: "MED-0001", id: "14b3231c-90ee-4fc8-92ed-20306225d734",
  brand_name: "Panadol", strength: "500 mg", pack_size: "20 tablets",
  dosage_form: { name: "Tablet" }, manufacturer: { name: "GSK" },
  retail: { name: { en: "Panadol" }, strength: { en: "500 mg" }, form: { en: "Tablet" } }
};

test("only the exact pack receives artwork and a new photo always wins", () => {
  assert.equal(packIllustration(medicine, ""), "/pack-illustrations/MED-0001.svg");
  assert.equal(packIllustration(medicine, "/verified.webp"), undefined);
  for (const change of [
    { sku: "../MED-0001" }, { id: "different" }, { brand_name: "Other" },
    { strength: "250 mg" }, { pack_size: "10 tablets" }, { manufacturer: null },
    { dosage_form: { name: "Capsule" } },
    { retail: { ...medicine.retail, strength: { en: "100 mg" } } }
  ]) assert.equal(packIllustration({ ...medicine, ...change }, ""), undefined);
});

test("public illustrations are self-contained and labeled, excluding unlisted records", () => {
  const base = new URL("../public/pack-illustrations/", import.meta.url);
  const ids = [1,2,3,4,8,9,12,13,14,15,16,20,21,29,30,44,45,46,47,48,49,50,51,56,57,59,60,61];
  const expected = ids.map(id => "MED-" + String(id).padStart(4, "0") + ".svg");
  assert.deepEqual(readdirSync(base).sort(), expected);
  for (const name of expected) {
    const svg = readFileSync(new URL(name, base), "utf8");
    assert.match(svg, />ILLUSTRATION<\/text>/);
    assert.match(svg, /xlink:href="data:image\/webp;base64,/);
    assert.doesNotMatch(svg, /<script|<foreignObject|\son\w+=|href="https?:/i);
    if (name === "MED-0061.svg") assert.doesNotMatch(svg, /100\s*mg/i);
  }
});
