import assert from "node:assert/strict";
import test from "node:test";
import { acknowledge, visibleSaved } from "../lib/favorites.ts";
import { activeOffer, purchaseMode, retailPack } from "../lib/storefront.ts";
import { productName } from "../lib/locale.ts";
import { prescriptionNote } from "../lib/status.ts";

const medicine = { brand_name:"Original source name", retail:{
  name:{en:"Agipcin",fa:"اجیپ سین",ps:"Agipcin"},
  pack:{en:"6 tablets",fa:"۶ تابلیت",ps:"۶ ګولۍ"},
  strength:{en:"500 mg",fa:"۵۰۰ م‌گ",ps:"۵۰۰ م‌ګ"}, image_url:null
}, image_url:"/evidence/unknown.png", dispensing_status:"unverified",prescription_required:false };

test("a verified retail projection takes precedence and an absent exact photo uses the neutral graphic", () => {
  assert.equal(productName(medicine,"en"),"Agipcin");
  assert.equal(productName(medicine,"fa-AF"),"اجیپ سین");
  assert.deepEqual(retailPack(medicine,"ps-AF"),{strength:"۵۰۰ م‌ګ",pack:"۶ ګولۍ",image:""});
});
test("unverified packs require review and a demo simulation can exercise either exact purchase workflow", () => {
  assert.equal(purchaseMode(medicine),"review");
  assert.equal(purchaseMode({...medicine,demo_purchase_mode:"standard"}),"standard");
  assert.equal(purchaseMode({...medicine,demo_purchase_mode:"prescription"}),"prescription");
});
test("a valid quote displays a discount only for an active promotion with a lower actual price", () => {
 const pricing = {regular_price:"100.00",selling_price:"90.00",promotion_id:"p",discount_percent:10};
 assert.deepEqual(activeOffer({price:"90.00",pricing}),{original:"100.00",percent:10});
 for(const p of [{...pricing,promotion_id:null},{...pricing,regular_price:"90.00"}])
   assert.equal(activeOffer({price:"90.00",pricing:p}),null);
});
test("favorite response preserves a newer offline edit and coalesces delivered add/removes", () => {
 const sent={a:{saved:true,revision:"1"},b:{saved:false,revision:"2"}};
 const current={ids:["b"],pending:{...sent,a:{saved:false,revision:"3"},c:{saved:true,revision:"4"}}};
 const state=acknowledge(current,sent,["a","other-device"]);
 assert.deepEqual(visibleSaved(state),["other-device","c"]);
 assert.deepEqual(Object.keys(state.pending),["a","c"]);
});
test("the demo rejection note is localized and a pharmacist's own words are preserved",()=>{
 assert.equal(prescriptionNote("Demo sample rejected.","ps-AF"),"ازمایښتي نسخه رد شوه.");
 assert.equal(prescriptionNote("Demo sample rejected.","fa-AF"),"نسخهٔ آزمایشی رد شد.");
 assert.equal(prescriptionNote("Original note","fa-AF"),"Original note");
});

