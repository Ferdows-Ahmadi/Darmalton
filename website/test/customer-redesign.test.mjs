import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {artFor, healthShortcut} from "../lib/design-copy.ts";
import {mobileCustomerSection} from "../lib/customer-navigation.ts";
const read=p=>readFileSync(new URL(p,import.meta.url),"utf8");
test("consumer health shortcuts keep clinical routing and use matching art in every language",()=>{
 for(const [slug,art] of [["calcium-channel-blockers-ccbs","heart"],["pain-relief","pain"],["kidney-stones","kidney"],["proton-pump-inhabitor-ppi","digestive"]]){assert.equal(artFor(slug),art);assert.ok(read("../public/redesign/category-"+art+".webp").length>100)}
 for(const l of ["en","fa-AF","ps-AF"])assert.notEqual(healthShortcut("calcium-channel-blockers-ccbs",l,"technical"),"technical");
});
test("redesigned bottom navigation and resized medicine rows retain the public routes",()=>{
 assert.equal(mobileCustomerSection("/categories/antibiotic"),"/categories");assert.equal(mobileCustomerSection("/account/orders/id"),"/orders");assert.equal(mobileCustomerSection("/prescriptions/upload"),"/prescriptions/upload");
 const c=read("../components/Catalogue.tsx");assert.match(c,/categoryRow=\{category\}/);assert.match(read("../components/MedicineGrid.tsx"),/category\?"category-list":"grid"/);
 assert.match(read("../components/ProductPurchase.tsx"),/approvedCartAction/);assert.match(read("../app/orders/[id]/page.tsx"),/status_history\.some/);
});
