import test from "node:test";
import assert from "node:assert/strict";
import { batchActions, batchPayload, minimumExpiry, productPayload, receipt } from "../lib/staff-pharmacy.ts";

function form(values) {
  const data=new FormData();
  for (const [name,value] of Object.entries(values)) data.set(name,value);
  return data;
}
const product={id:"pack",sku:"sku",kind:"medicine",version:"current",selling_unit:"pack",status:"ACTIVE",
  strength:"10 mg",pack_size:"20",manufacturer_id:"manufacturer",classification:"prescription",selling_price:"110.00"};
const lot={id:"lot",available_quantity:6,quality_status:"QUARANTINED"};
const stock={quantity:"9",purchase_price:"87.35",selling_price:"110.25",batch_number:"lot",expiry_date:"2029-01-01",
  quality_status:"PENDING",inspection_notes:"checked",supplier_id:"supplier",storage_location_id:"shelf"};

test("one create request separates cost from price, keeps conclusive evidence and includes only selected reference keys",()=>{
  const values=form({...stock,brand_name:"Product",manufacturer_id:"new",manufacturer_name:"Manufacturer",
    category_id:"category",category_name:"unselected",dosage_form_id:"form",classification:"prescription",
    evidence:"verified pack",photo_confirmed:"on",photo:"not in JSON",version:"spoofed",role:"ADMIN"});
  const body=productPayload(values,"medicine");
  assert.deepEqual(body,{kind:"medicine",brand_name:"Product",manufacturer_name:"Manufacturer",category_id:"category",
    dosage_form_id:"form",classification:"prescription",evidence:"verified pack",selling_price:"110.25",
    stock:{...stock,quantity:9,invoice_number:""},photo_confirmed:true});
});

test("recording a new lot references the selected pack version and never writes expired-history fields",()=>{
  const received=receipt(form({...stock,version:"forged",batch_id:"old",selling_unit:"edited",status:"ACTIVE"}),product);
  assert.deepEqual(received,{...stock,quantity:9,version:"current",invoice_number:""});
  const previouslyUnknown=receipt(form({...stock,selling_unit:"box"}),{...product,selling_unit:""});
  assert.equal(previouslyUnknown.selling_unit,"box");
  assert.equal(minimumExpiry(new Date("2027-01-31T19:30:00Z")),"2027-02-02");
});

test("inline reference records replace IDs without fabricating verification",()=>{
  const body=receipt(form({...stock,supplier_id:"new",storage_location_id:"new",company_name:"Company",
    primary_phone:"123",warehouse_name:"Store",branch_id:"assigned"}));
  assert.equal(body.location.branch_id,"assigned");
  assert.equal(body.supplier.company_name,"Company");
  assert.equal(body.supplier.verified,false);
  assert.equal("supplier_id" in body || "storage_location_id" in body,false);
});

test("partial edits cannot alter SKU, kind, version, or locked pack identities by omission",()=>{
  const values=form({sku:"different",kind:"other",version:"wrong",selling_price:"120.00",
    classification:"prescription",status:"INACTIVE",purchase_price:"private"});
  assert.deepEqual(productPayload(values,"medicine",product),{version:"current",selling_price:"120.00",status:"INACTIVE"});
});

test("historical, recalled, unverified, expired or depleted lots cannot be released",()=>{
  assert.deepEqual(batchActions(product,{...lot,historical:true}),[]);
  assert.ok(batchActions(product,lot).includes("APPROVE"));
  for (const [key,value] of [["recalled",true],["expired",true],["quality_status","REJECTED"],["available_quantity",0]]) {
    const locked={...lot,[key]:value};
    assert.ok(!batchActions(product,locked).includes("APPROVE"));
    assert.throws(()=>batchPayload(form({}),product,locked,"PRICES"));
  }
  assert.ok(!batchActions({...product,classification:"unverified"},lot).includes("APPROVE"));
  assert.ok(!batchActions({...product,status:"INACTIVE"},lot).includes("APPROVE"));
});

test("each lot action submits only its own fields, reference, note and immutable version",()=>{
  const values=form({...stock,notes:"reason",reference:"document",batch_id:"other",version:"wrong"});
  const base={batch_id:"lot",version:"current",notes:"reason"};
  assert.deepEqual(batchPayload(values,product,lot,"DAMAGE"),{...base,action:"DAMAGE",quantity:9});
  assert.deepEqual(batchPayload(values,product,lot,"RECALL"),{...base,action:"RECALL",reference:"document"});
  assert.deepEqual(batchPayload(values,product,lot,"PRICES"),{...base,purchase_price:"87.35",selling_price:"110.25"});
});
