import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import { parentPath,staffNavigation,staffNavigationForRole } from "../lib/staff-navigation.ts";
import { financeDates } from "../lib/staff-finance.ts";
const shell=fs.readFileSync("components/staff/StaffShell.tsx","utf8");
const home=fs.readFileSync("app/staff/page.tsx","utf8");
const pharmacy=["/staff","/staff/medicines","/staff/orders","/staff/customers","/staff/inventory","/staff/finance"];
const content=["banners","announcements","pages","health-articles","featured-medicines"].map(s=>"/staff/cms/"+s);
const paths=(role,rights)=>staffNavigationForRole(role,rights).map(g=>g.items.map(([url])=>url));

test("six pharmacy links and five content links, translated without duplicates",()=>{
  assert.deepEqual(paths("ADMIN"),[pharmacy,content]);
  assert.equal(new Set(staffNavigation.map(([url])=>url)).size,11);
  for(const [,labels] of staffNavigation)assert.ok(labels.length===3&&labels.every(s=>s.trim()));
});
test("role navigation and account settings match delegated access",()=>{
  assert.deepEqual(paths("CONTENT"),[content]);
  assert.deepEqual(paths("COURIER"),[]);
  assert.deepEqual(paths("CUSTOMER"),[]);
  assert.deepEqual(paths("PHARMACIST",{pharmacy:true,content:true}),[pharmacy.slice(0,5),content]);
  assert.deepEqual(paths("STAFF",{content:false,pharmacy:false}),[["/staff","/staff/orders","/staff/customers"]]);
  assert.match(shell,/a\.payments&&<Link href="\/staff\/payment-methods"/);
  assert.match(shell,/account\.role === "COURIER".*router.replace\("\/staff\/deliveries"\)/);
});
test("stats open the selected filter, privileges guard inventory and sales",()=>{
  for (const filter of ["available","out","low","expiring","expired"])assert.ok(home.includes("inventory?filter="+filter));
  assert.ok(home.includes("orders?status=PENDING")&&home.includes("orders?scope=today"));
  assert.ok(home.includes("a.pharmacy&&action")&&home.includes("stock?.stock_visible")&&home.includes("d.finance&&"));
});
test("nested tools highlight their operational parent",()=>{
  for(const [path,target] of [["returns","orders"],["deliveries","orders"],["purchase","inventory"],["medicines/import","medicines"],["cms/pages","cms/pages"]])
    assert.equal(parentPath("/staff/"+path),"/staff/"+target);
});
test("Kabul date presets include the full prior month across year boundaries",()=>{
  const ranges=financeDates(new Date("2026-12-31T19:31:00Z"));
  assert.deepEqual(ranges[4],{from:"2026-12-01",to:"2026-12-31"});
  assert.deepEqual(ranges[2],{from:"2026-12-26",to:"2027-01-01"});
});
