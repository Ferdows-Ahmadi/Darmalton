import assert from "node:assert/strict";
import test from "node:test";
import { prescriptionLabel, purchaseMode } from "../lib/storefront.ts";

test("a recorded prescription warning stays visible while clearance remains blocked", () => {
  const pack = { dispensing_status: "unverified", prescription_required: true };
  assert.equal(prescriptionLabel(pack), "requiresRx");
  assert.equal(purchaseMode(pack), "review");
  assert.equal(prescriptionLabel({ ...pack, prescription_required: false }), "pendingReview");
  assert.equal(prescriptionLabel({ dispensing_status: "prescription" }), "requiresRx");
  assert.equal(prescriptionLabel({ dispensing_status: "non_prescription" }), "noPrescription");
});
