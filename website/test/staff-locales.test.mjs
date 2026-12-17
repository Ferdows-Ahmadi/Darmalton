import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import test from "node:test";
import { staffCopy, staffText } from "../lib/staff-copy.ts";
import { prescriptionActionLabels, prescriptionStatusLabels } from "../lib/staff-prescriptions.ts";
import { inventoryStatusLabel, inventoryAdjustmentTypes, inventoryQualityStatuses } from "../lib/staff-inventory.ts";

test("primary staff forms translate authored labels across three locales",()=>{
  const labels=[...Object.values(prescriptionActionLabels),...Object.values(prescriptionStatusLabels),
    ...[...inventoryAdjustmentTypes,...inventoryQualityStatuses].map(inventoryStatusLabel)];
  for (const manager of ["Order","User","Inventory","Prescription"]) {
    const source=readFileSync(new URL("../components/staff/Staff"+manager+"Manager.tsx",import.meta.url),"utf8");
    labels.push(...Array.from(source.matchAll(/local\("([^"]+)"\)/g),match=>match[1]));
  }
  for (const label of labels) {
    assert.ok(staffCopy[label],label);
    assert.equal(staffText("fa-AF",label),label);
    assert.match(staffText("en",label),/[a-z]/i);
    assert.match(staffText("ps-AF",label),/[\u0600-\u06ff]/);
  }
});
test("unrecognized text is left untouched by interface localization",()=>{
  for (const locale of ["fa-AF","ps-AF","en"]) {
    assert.equal(staffText(locale,"QA-01"),"QA-01");
  }
});
