import test from "node:test";
import assert from "node:assert/strict";
import {canEnable,canSubmitHandover,editableMethod,financePath,kabulDate,previousKabulDay,moneyKnown,reconciliationActions} from "../lib/staff-finance.ts";

test("Kabul periods and expense attestations respect midnight, including year rollover",()=>{
  const now=new Date("2026-12-31T19:30:00.000Z");
  assert.equal(kabulDate(now),"2027-01-01");
  assert.equal(previousKabulDay(now),"2026-12-31");
  assert.equal(financePath(previousKabulDay(now),kabulDate(now)),"staff/finance/?from=2026-12-31&to=2027-01-01");
  assert.equal(financePath("",""),"staff/finance/");
});
test("unknown costs and profits are distinct from genuine zero and losses",()=>{
  for(const raw of [undefined,null,"",false,0,NaN,"NaN","1.001"]) assert.equal(moneyKnown(raw),false);
  for(const raw of ["0.00","-24.80","120"]) assert.equal(moneyKnown(raw),true);
});
test("cash and bank controls stay deployment-only and gateway activation needs certification and saved reference",()=>{
  const provider={code:"HESABPAY",configured:true,merchant_reference:"merchant"};
  assert.equal(canEnable(provider),true);
  assert.equal(canEnable({...provider,configured:false}),false);
  assert.equal(canEnable({...provider,merchant_reference:""}),false);
  for (const code of ["CASH_ON_DELIVERY","BANK_TRANSFER"]) {
    assert.equal(editableMethod({...provider,code}),false);
    assert.equal(canEnable({...provider,code}),false);
  }
});
test("only the administrator sees matching pending cash confirmations and shortages must be reconciled",()=>{
  const row={payment_method:"CASH_ON_DELIVERY",payment_status:"PAID",state:"DELIVERED",collected:"120.00",
    expected:"120.00",requested_amount:"120.00",handover_status:"PENDING"};
  assert.deepEqual(reconciliationActions(row,true),["SETTLE","REJECT_HANDOVER"]);
  assert.deepEqual(reconciliationActions(row,false),[]);
  assert.deepEqual(reconciliationActions({...row,collected:"100.00"},true),["REJECT_HANDOVER"]);
  assert.deepEqual(reconciliationActions({...row,handover_status:"REJECTED"},true),["ADJUST"]);
  assert.deepEqual(reconciliationActions({...row,settled_at:"timestamp"},true),[]);
  assert.deepEqual(reconciliationActions({...row,payment_method:"BANK_TRANSFER"},true),[]);
});
test("legacy collections stay open for courier submission until independently confirmed",()=>{
  const row={payment_method:"CASH_ON_DELIVERY",payment_status:"PAID",state:"DELIVERED",collected:"120.00",
    expected:"120.00",requested_amount:null,handover_status:"NONE",settled_at:null};
  for(const handover_status of ["NONE","REJECTED"]) {
    const open={...row,handover_status};
    assert.equal(canSubmitHandover(open),true);
    assert.deepEqual(reconciliationActions(open,true),["ADJUST"]);
    assert.deepEqual(reconciliationActions(open,false),["ADJUST"]);
  }
  for(const change of [{collected:"90.00"},{payment_status:"UNPAID"},{payment_method:"BANK_TRANSFER"},
    {settled_at:"timestamp"},{handover_status:"PENDING"},{handover_status:"CONFIRMED"}]) {
    assert.equal(canSubmitHandover({...row,...change}),false);
  }
});
