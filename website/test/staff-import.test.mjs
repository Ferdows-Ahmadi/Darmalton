import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";

const component = fs.readFileSync("components/staff/StaffMedicineImport.tsx", "utf8");
import { staffNavigationForRole } from "../lib/staff-navigation.ts";

test("bulk import is visible only to administrators", () => {
  for (const role of ["ADMIN", "STAFF", "PHARMACIST", "COURIER"]) {
    const visible = staffNavigationForRole(role).some(group =>
      group.items.some(([path]) => path === "/staff/medicines/import"));
    assert.equal(visible, false);
  }
  const products=fs.readFileSync("components/staff/UnifiedProducts.tsx","utf8");
  assert.match(products,/admin\s*&&\s*\(?\s*<details>[\s\S]*href="\/staff\/medicines\/import"/);
  assert.match(component, /viewer\?\.role !== "ADMIN"/);
});

test("bulk import requires preview before explicit confirmation", () => {
  assert.match(component, /staff\/medicine-imports\/preview\//);
  assert.match(component, /setConfirmOpen\(true\)/);
  assert.match(component, /staff\/medicine-imports\/\$\{job\.id\}\/confirm\//);
  assert.match(component, /summary\?\.error_count === 0/);
});

test("bulk import exposes all safe existing-record policies", () => {
  assert.match(component, /CREATE_NEW/);
  assert.match(component, /UPDATE_EXISTING/);
  assert.match(component, /SKIP_EXISTING/);
  assert.match(component, /موجودی هرگز بازنویسی نمی‌شود/);
});

test("bulk import presents grouped row-level errors and a template", () => {
  assert.match(component, /errorsBySheet/);
  assert.match(component, /item\.row/);
  assert.match(component, /item\.field/);
  assert.match(component, /medicine-imports\/template\//);
});
