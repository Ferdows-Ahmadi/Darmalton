import assert from "node:assert/strict";import test from "node:test";import{orderActions}from"../lib/staff-orders.ts";import{returnActions}from"../lib/staff-returns.ts";
test("order controls mirror server transition graph",()=>{assert.deepEqual(orderActions("READY_FOR_DELIVERY"),["CANCELLED"]);assert.deepEqual(orderActions("PENDING"),["CONFIRMED","CANCELLED","REJECTED"]);assert.deepEqual(orderActions("OUT_FOR_DELIVERY"),["DELIVERED"]);assert.deepEqual(orderActions("DELIVERED"),[]);});
test("return controls separate approval, receipt, verification and refund record",()=>{assert.deepEqual(returnActions("REQUESTED","REQUESTED"),["approve","reject"]);assert.deepEqual(returnActions("RECEIVED","DELIVERED"),["verify"]);assert.deepEqual(returnActions("REFUND_PENDING","DELIVERED"),["complete-refund"]);});
import {availableTransitions,manualReceipt,orderStatusLabel,staffHistoryNote,staffOrderLink} from "../lib/staff-orders.ts";

test("history translates only recognized service notes for the corresponding order state", () => {
  for (const [status,note] of [
    ["PENDING","Order placed"], ["OUT_FOR_DELIVERY","courier_pickup"],
    ["DELIVERED","courier_delivered"], ["CANCELLED","cancelled_before_pickup"],
    ["CANCELLED","returned_to_quarantine"]
  ]) {
    assert.doesNotMatch(staffHistoryNote(status,note,"en"),/_/);
    for (const lang of ["fa-AF","ps-AF"]) {
      assert.match(staffHistoryNote(status,note,lang),/[\u0600-\u06ff]/);
      assert.equal(staffHistoryNote("PREPARING",note,lang),note);
      assert.equal(staffHistoryNote(status,note+" · SKU-17",lang),note+" · SKU-17");
    }
  }
});

test("finance handover history distinguishes each stage in all three staff languages", () => {
  const stages = ["HANDOVER_CASH", "REJECT_HANDOVER", "SETTLE"];
  for (const locale of ["en","fa-AF","ps-AF"]) {
    const labels = stages.map(stage => orderStatusLabel(stage,locale));
    assert.equal(new Set(labels).size, stages.length);
    for (const label of labels) assert.match(label,locale==="en" ? /cash/i : /^[\u0600-\u06ff\s\u200c]+$/);
    assert.equal(orderStatusLabel("HESABPAY",locale),"HesabPay");
  }
  assert.equal(orderStatusLabel("SETTLE","fa-AF"),"تحویل پول تأیید شد");
  assert.equal(orderStatusLabel("FAILED","ps-AF"),"تادیه ناکامه شوه");
});

test("order and inventory links preserve a single reference without adding unrelated filters", () => {
  const reference = "OP-11+تجربه&status=CANCELLED#entry";
  for (const path of ["/staff/orders", "/staff/inventory/ledger"]) {
    const link = new URL(staffOrderLink(path,reference),"https://example.test");
    assert.equal(link.pathname,path);
    assert.equal(link.hash,"");
    assert.deepEqual([...link.searchParams],[["search",reference]]);
  }
});
test("manual receipts require an independent administrator and the matching finance branch",()=>{
  const row={branch_id:"a",customer_id:"customer",payment_method:"BANK_TRANSFER",payment_status:"PENDING",status:"PENDING"};
  const viewer={id:"admin",role:"ADMIN"},duties=[{duty:"FINANCE",branch_id:"a"}];
  assert.equal(manualReceipt(row,viewer,duties),"confirm-transfer");
  assert.equal(manualReceipt({...row,branch_id:"b"},viewer,duties),null);
  assert.equal(manualReceipt({...row,customer_id:"admin"},viewer,duties),null);
  assert.equal(manualReceipt(row,{...viewer,role:"PHARMACIST"},duties),null);
  const cash={...row,payment_method:"CASH_ON_DELIVERY",payment_status:"UNPAID",status:"DELIVERED"};
  assert.equal(manualReceipt(cash,viewer,duties),"confirm-cash");
  assert.equal(manualReceipt({...cash,assigned_delivery:true},viewer,duties),null);
});
test("awaiting payment, custody and clinical restrictions constrain transitions",()=>{
  const rx={status:"PENDING",prescription_id:"prescription"};
  assert.deepEqual(availableTransitions(rx,false,false),["CANCELLED","REJECTED"]);
  assert.ok(availableTransitions(rx,true,false).includes("CONFIRMED"));
  assert.ok(!availableTransitions(rx,true,true).includes("CONFIRMED"));
  assert.deepEqual(availableTransitions({...rx,payment_method:"HESABPAY",payment_status:"PENDING"},true,false),["CANCELLED","REJECTED"]);
  assert.deepEqual(availableTransitions({assigned_delivery:true,status:"READY_FOR_DELIVERY"},true,false),[]);
});
