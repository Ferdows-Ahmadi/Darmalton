import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";

import { dashboardMetricsForRole } from "../lib/staff-dashboard.ts";
import { staffNavigation, staffNavigationForRole } from "../lib/staff-navigation.ts";

const shell = fs.readFileSync("components/staff/StaffShell.tsx", "utf8");

function paths(role) {
  return staffNavigationForRole(role).flatMap((group) => group.items.map(([href]) => href));
}

test("staff navigation is grouped without duplicate operational destinations", () => {
  const allPaths = staffNavigation.map(([href]) => href);
  assert.equal(new Set(allPaths).size, allPaths.length);
  assert.ok(allPaths.includes("/staff/medicines"));
  assert.ok(allPaths.includes("/staff/manufacturers"));
  assert.ok(allPaths.includes("/staff/cms/banners"));
});

test("sensitive navigation follows backend role permissions", () => {
  assert.equal(paths("STAFF").includes("/staff/prescriptions"), false);
  assert.equal(paths("PHARMACIST").includes("/staff/prescriptions"), true);
  assert.equal(paths("PHARMACIST").includes("/staff/users"), false);
  assert.equal(paths("ADMIN").includes("/staff/users"), true);
});

test("dashboard does not show inaccessible prescription work to ordinary staff", () => {
  assert.equal(dashboardMetricsForRole("STAFF").some(([key]) => key.includes("prescription")), false);
  assert.equal(dashboardMetricsForRole("ADMIN").some(([key]) => key === "new_prescriptions"), false);
  assert.equal(dashboardMetricsForRole("ADMIN", true).some(([key]) => key === "new_prescriptions"), true);
  assert.deepEqual(dashboardMetricsForRole("COURIER", true), []);
  assert.equal(paths("ADMIN").includes("/staff/clinical-safety"), false);
  for (const role of ["ADMIN", "STAFF"]) {
    const links = staffNavigationForRole(role, true).flatMap(group => group.items.map(([href]) => href));
    assert.ok(links.includes("/staff/clinical-safety") && links.includes("/staff/prescriptions"));
  }
});

test("nested operational routes suppress the broader parent active state", () => {
  assert.match(shell, /moreSpecificMatch/);
  assert.match(shell, /!moreSpecificMatch/);
});

test("couriers can navigate only to their assigned deliveries", () => {
  assert.deepEqual(paths("COURIER"), ["/staff/deliveries"]);
});

test("pharmacists can complete supplier, stock and support work, and finance requires admin", () => {
  assert.deepEqual(paths("PHARMACIST").sort(), ["/staff", "/staff/inventory", "/staff/medicines",
    "/staff/orders", "/staff/prescriptions", "/staff/products", "/staff/catalogue", "/staff/settings", "/staff/support", "/staff/clinical-safety", "/staff/returns", "/staff/reports", "/staff/deliveries"].sort());
  assert.ok(paths("ADMIN").includes("/staff/catalogue"));
  assert.ok(!paths("STAFF").includes("/staff/catalogue"));
  for (const role of ["ADMIN", "STAFF", "PHARMACIST", "COURIER", "CUSTOMER"]) {
    for (const path of ["/staff/finance", "/staff/payment-methods"]) {
      assert.equal(paths(role).includes(path), role === "ADMIN");
    }
  }
  assert.deepEqual(paths("CUSTOMER"), []);
  for (const [, labels] of staffNavigation) assert.ok(labels.length === 3 && labels.every(label => label.trim()));
});
