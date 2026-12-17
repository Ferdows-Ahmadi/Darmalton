import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";
import { marketplaceCopy, marketplaceText } from "../lib/marketplace-copy.ts";
import * as designCopy from "../lib/design-copy.ts";
import { cmsText } from "../lib/cms-locale.ts";
import { formatMoney, localizeDigits, textFor } from "../lib/locale.ts";
import { checkoutError } from "../lib/checkout-feedback.ts";
import * as illustrations from "../lib/pack-illustration.ts";
import * as storefront from "../lib/storefront.ts";

const require = createRequire(import.meta.url);
function loadComponent(path, dependencies) {
  const output = ts.transpileModule(readFileSync(new URL(path, import.meta.url), "utf8"), {
    compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 }
  }).outputText;
  const loaded = { exports: {} };
  const resolve = name => dependencies[name] ?? ({ "@/lib/storefront": storefront, "@/lib/pack-illustration": illustrations }[name]) ?? (name.startsWith("react") ? require(name) : name.endsWith(".css") ? { default: {} } : {});
  new Function("require", "module", "exports", output)(resolve, loaded, loaded.exports);
  return loaded.exports;
}
function nodes(tree) {
  if (!tree || typeof tree !== "object") return [];
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  if (typeof tree.type === "function") return nodes(tree.type(tree.props));
  return [tree, ...nodes(tree.props?.children)];
}
function content(tree) {
  if (Array.isArray(tree)) return tree.map(content).join("");
  if (typeof tree === "string" || typeof tree === "number") return String(tree);
  if (!tree) return "";
  if (typeof tree.type === "function") return content(tree.type(tree.props));
  return content(tree.props?.children);
}
const {CareHome} = loadComponent("../components/design/CareHome.tsx", {"next/link":{default:"a"},"next/image":{default:"img"},"../ProductSearch":{ProductSearch:"search"},"./CareIcon":{CareIcon:"icon"},"@/lib/design-copy":designCopy,"@/lib/locale":{textFor}});
const { MarketplaceHome } = loadComponent("../components/home/MarketplaceHome.tsx", {
  "next/link": { default: "a" }, "next/image": { default: "img" },
  "@/lib/storefront-policy": { isOrderingOpen: () => false },
  "../design/CareIcon": { CareIcon: "icon" },
  "./AppPromotion": { AppPromotion: "app-promotion" },
  "../design/CareHome": {CareHome}, "@/lib/design-copy":designCopy,
  "@/lib/marketplace-copy": { marketplaceText }, "@/lib/cms-locale": { cmsText },
  "@/lib/storefront": storefront,
  "@/components/HeroCarousel": { HeroCarousel: "hero" },
  "@/components/MedicineCard": { MedicineCard: "medicine-card" },
  "@/components/PublicAnnouncements": { PublicAnnouncements: "announcements" },
  "@/components/StoreUI": { State: "state" }
});
// Pure unit fixtures only; never persisted to the API or used for screenshots.
const medicines = Array.from({ length: 40 }, (_, i) => ({
  id: `fixture-${i}`, sku: `sku-${i}`, family_code: `family-${i}`, strength: "5mg",
  brand_name: "Untranslated Brand", prescription_required: i < 20, dispensing_status: i < 20 ? "prescription" : "non_prescription",
  shopper_category: i < 20 ? "medicines" : i < 28 ? "vitamins-supplements" : "personal-care"
}));
const photographed = medicines.slice(20).map(m => ({...m, retail: {image_url: "/unit.png", curated: true}}));
const data = {
  cms: { heroes: [], announcements: [], featuredMedicines: [], articles: [] }, medicines: [...medicines.slice(0,20), ...photographed], photographed: [...photographed.slice(8,14), ...photographed],
  categories: [{ id: "category", name: "Antibiotic", slug: "antibiotic" }],
  manufacturers: [{ id: "maker", name: "Original Maker", product_count: 1 }]
};

test("Pashto reuses marketplace structure, destinations, assets and source medicine data", () => {
  const before = JSON.stringify(data);
  const fa = nodes(MarketplaceHome({ ...data, locale: "fa-AF" }));
  const ps = nodes(MarketplaceHome({ ...data, locale: "ps-AF" }));
  const en = nodes(MarketplaceHome({ ...data, locale: "en" }));
  const geometry = tree => tree.map(({ type, props }) => ({ type, href: props.href, src: props.src, width: props.width, height: props.height, medicine: props.medicine, presentation: props.presentation }));
  assert.deepEqual(geometry(ps), geometry(fa));
  assert.deepEqual(geometry(en), geometry(fa));
  assert.equal(en.find(n => n.type === "nav").props["aria-label"], "Pharmacy services");
  assert.equal(en.filter(n=>n.type==="app-promotion").length,1);
  assert.ok(en.some(n=>n.props.href==="/prescription-help"));
  assert.ok(!en.some(n=>n.props.href==="/prescriptions/upload"));
  assert.equal(JSON.stringify(data), before);
  const faHeadings = fa.filter(n => n.type === "h2").map(content);
  const psHeadings = ps.filter(n => n.type === "h2").map(content);
  assert.deepEqual(faHeadings.slice(0, 4), ["دسته‌بندی محصولات", "داروها و محصولات صحی", "ویتامین‌ها و مکمل‌ها", "فهرست دواها"]);
  assert.deepEqual(psHeadings.slice(0, 4), ["د توکو کټګورۍ", "درمل او روغتیایي توکي", "ویټامینونه او بشپړوونکي", "د درملو لېست"]);
  assert.equal(ps.find(n => n.type === "nav").props["aria-label"], "د درملتون خدمتونه");
  const psText = content(MarketplaceHome({ ...data, locale: "ps-AF" }));
  for (const copy of Object.values(marketplaceCopy)) assert.ok(!psText.includes(copy["fa-AF"]), `Dari UI leaked: ${copy["fa-AF"]}`);
});

test("homepage CMS source titles stay source content when Pashto fields do not exist", () => {
  const cms = { ...data.cms, articles: [{ id: "fixture", slug: "fixture", title: "Original source title", title_dari: "عنوان اصلی" }] };
  const ps = nodes(MarketplaceHome({ ...data, cms, locale: "ps-AF" }));
  const fa = nodes(MarketplaceHome({ ...data, cms, locale: "fa-AF" }));
  assert.equal(content(ps.find(n => n.props.href === "/health/fixture")), "Original source title←");
  assert.equal(content(fa.find(n => n.props.href === "/health/fixture")), "عنوان اصلی←");
});

test("CMS features resolve a family's catalogue representative even outside the Home listing page", async () => {
  const representative = { ...photographed[0], id: "canonical", sku: "A" };
  const singleton = { ...photographed[2], family_code: "" };
  const paths = [];
  const { publicHomeCms } = loadComponent("../lib/public-cms.ts", {
    "./server-api": { publicApi: async path => {
      if (path.startsWith("cms/featured-medicines/")) return { results: [
        { medicine_id: "other-pack", family_code: representative.family_code },
        { medicine_id: "sibling", family_code: representative.family_code },
        { medicine_id: singleton.id, family_code: "" }
      ] };
      if (path.startsWith("cms/")) return { results: [] };
      paths.push(path);
      if (path === `medicines/${singleton.id}/`) return singleton;
      const query = new URL(path, "https://example.test/").searchParams;
      assert.equal(query.get("family_listing"), "true");
      assert.equal(query.get("include_variants"), "false");
      assert.equal(query.get("family_code"), representative.family_code);
      return { results: [representative] };
    } }
  });
  const cms = await publicHomeCms();
  assert.equal(paths.length, 2);
  const cards = nodes(MarketplaceHome({ ...data, cms, photographed: [], medicines: [singleton], locale: "en" }))
    .filter(node => node.type === "medicine-card");
  assert.deepEqual(cards.map(node => node.props.medicine.id), [representative.id, singleton.id]);
});

test("list cards link to the exact displayed pack without quick purchase in both layouts", () => {
  const medicine = { ...medicines[0], dosage_form: { name: "Tablet" }, pack_size: "20 tablets",
    price: "85", in_stock: true, prescription_required: true, image_url: "/packA.png" };
  const { MedicineCard } = loadComponent("../components/MedicineCard.tsx", {
    "./LocaleProvider": { useLocale: () => ({ locale: "en", t: key => textFor("en", key) }) },
    "@/lib/locale": { formatMoney, localizeDigits, productName: row => row.brand_name },
    "@/lib/storefront": storefront, "next/link": { default: "a" },
    "./MedicineMedia": { MedicineMedia: "pack-photo" }, "./AddToCart": { AddToCart: "purchase" }
  });
  for (const presentation of [undefined, "marketplace"]) {
    const card = MedicineCard({ medicine, presentation });
    const elements = nodes(card);
    assert.ok(elements.filter(node => node.type === "a").every(node => node.props.href === `/medicines/${medicine.id}`));
    assert.ok(elements.some(node => node.type === "a"));
    assert.ok(!elements.some(node => node.type === "purchase"));
    assert.equal(elements.find(node => node.type === "pack-photo").props.imageUrl, medicine.image_url);
    const reported = MedicineCard({ medicine: { ...medicine, in_stock: false, pharmacy_in_stock: true }, presentation });
    assert.match(content(reported), /In stock at pharmacy/);
    assert.doesNotMatch(content(reported), /Unavailable/);
    assert.ok(!nodes(reported).some(n => n.type === "purchase"));
    const copy = content(card);
    for (const value of ["5mg", "20 tablets", "85 AFN", "In stock", "Prescription required"]) assert.ok(copy.includes(value));
    assert.doesNotMatch(copy, /variants?|select|[✓✔]/i);
  }
});

test("Dari cards show compact availability alongside dispensing labels and exact pack links", () => {
  const { MedicineCard } = loadComponent("../components/MedicineCard.tsx", {
    "./LocaleProvider": { useLocale: () => ({ locale: "fa-AF", t: key => textFor("fa-AF", key) }) },
    "@/lib/locale": { formatMoney, localizeDigits, productName: row => row.brand_name },
    "next/link": { default: "a" }, "./AddToCart": { AddToCart: "purchase" }
  });
  for (const [status, required, notice] of [
    ["prescription", true, "نیازمند نسخه"],
    ["unverified", true, "نیازمند نسخه"],
    ["unverified", false, "در حال بررسی"]
  ]) {
    const medicine = { ...medicines[0], dispensing_status: status, prescription_required: required, dosage_form: { name: "Tablet" },
      price: "120", in_stock: false, available_quantity: 0, pharmacy_in_stock: true };
    const card = nodes(MedicineCard({ medicine }));
    assert.equal(content(card.find(node => node.props["data-available"] === true)), "موجود");
    assert.ok(card.some(node => node.type === "span" && content(node) === notice));
    assert.ok(card.some(node => node.props.href === `/medicines/${medicine.id}`));
    assert.ok(!card.some(node => node.type === "purchase"));
  }
});

test("Pashto marketplace cart action shows localized UI fallback without raw backend text", async () => {
  const messages = [];
  let state = 0;
  const { AddToCart } = loadComponent("../components/AddToCart.tsx", {
    "@/lib/storefront-policy": { isOrderingOpen: () => true },
    react: { useState: () => ++state === 1 ? [false, () => {}] : ["", value => messages.push(value)] },
    "./LocaleProvider": { useLocale: () => ({ locale: "ps-AF", t: key => textFor("ps-AF", key) }) },
    "next/navigation": { useRouter: () => ({ push: () => {} }) },
    "@/lib/api": { ApiError: class extends Error {}, apiFetch: async () => { throw new Error("PRIVATE_BACKEND_SENTINEL"); } },
    "@/lib/checkout-feedback": { checkoutError }
  });
  const tree = AddToCart({ medicine: { ...medicines[0], prescription_required: false, dispensing_status:"non_prescription", in_stock: true, price: "10" } });
  await nodes(tree).find(n => n.type === "button").props.onClick();
  assert.equal(messages.at(-1), textFor("ps-AF", "connection"));
  assert.doesNotMatch(messages.at(-1), /PRIVATE_BACKEND_SENTINEL/);
});

test("search suggestions expose the linked pack and ignore responses for an earlier query", () => {
  const first = { id: "small", family_code: "two-packs", brand_name: "Example",
    dosage_form: { name: "Tablet" }, pack_size: "6 tablets", strength: "250 mg", price: "60", in_stock: true };
  const other = { ...first, id: "large", pack_size: "12 tablets", strength: "500 mg", price: "110", in_stock: false };
  function render(currentQuery, pharmacy_in_stock = false, locale = "en") {
    const states = [currentQuery, { query: "exa", results: [{ ...other, pharmacy_in_stock, family_variants: [first, other] }] }, -1, true, false];
    const { ProductSearch } = loadComponent("../components/ProductSearch.tsx", {
      react: { useState: () => [states.shift(), () => {}], useRef: () => ({ current: null }), useEffect: () => {} },
      "next/link": { default: "a" }, "next/image": { default: "img" },
      "next/navigation": { usePathname: () => "/shop", useRouter: () => ({}) },
      "./LocaleProvider": { useLocale: () => ({ locale, t: key => textFor(locale, key) }) },
      "./MedicineMedia": { MedicineMedia: "img" }, "./StoreUI": { Icon: "span" },
      "@/lib/locale": { formatMoney, localizeDigits, productName: row => row.brand_name },
      "@/lib/storefront": storefront,
      "@/lib/customer-navigation": { desktopCustomerSection: () => "/shop" }
    });
    return nodes(ProductSearch()).filter(n => n.props.role === "option");
  }
  const [option] = render("exa");
  assert.equal(option.props.href, "/medicines/large");
  assert.match(content(option), /500 mg · 12 tablets · Tablet/);
  assert.match(content(option), /110 AFN · Unavailable/);
  assert.match(content(render("exa", true)[0]), /110 AFN · In stock at pharmacy/);
  assert.ok(content(render("exa", true, "fa-AF")[0]).endsWith(" · موجود"));
  assert.doesNotMatch(content(option), /250 mg|variants available/i);
  assert.deepEqual(render("different"), []);
});
test("Home reserves distinct representative packs for the five populated shelves of verified synthetic packs", () => {
  const seed=Array.from({length:12},(_,i)=>({...photographed[i],shopper_category:"vitamins-supplements",
    dispensing_status:"non_prescription",retail:{image_url:"/pack-"+i+".webp",curated:i<6},
    pricing:i>=9?{promotion_id:"offer-"+i}:null}));
  const rendered=nodes(MarketplaceHome({...data,medicines:[...seed,...medicines.slice(0,6)],photographed:seed,
    offers:seed.slice(9),locale:"en"})).filter(n=>n.props?.["data-home-shelf"]);
  assert.equal(rendered.length,5);
  const sets=rendered.map(section=>nodes(section).filter(n=>n.type==="medicine-card").map(n=>n.props.medicine.id));
  assert.deepEqual(sets.map(s=>s.length),[4,3,4,1,6]);
  assert.equal(new Set(sets.flat()).size,sets.flat().length);
  assert.equal(nodes(rendered[3]).find(n=>n.type==="a").props.href,"/shop");
});
test("Home can use uploaded photos from the regular listing if the photo filter is empty", () => {
  const plain = { ...medicines[0], prescription_required: true };
  const pack = { ...photographed[0], prescription_required: true };
  const tree = nodes(MarketplaceHome({
    ...data, photographed: [], medicines: [plain, pack], locale: "en"
  }));
  const cards = tree.filter(n => n.type === "medicine-card");
  assert.deepEqual(cards.map(n => n.props.medicine.id), [pack.id, plain.id]);
});
test("a retail fallback verdict supersedes stale retail links and raw upload URLs",()=>{
  const m={...photographed[0],image_url:"/raw-upload.png",retail:{image_kind:"fallback",strength:{en:"500 mg"},pack:{en:"6 tablets"},image_url:"/stale.png",thumbnail_url:"/stale.png",detail_image_url:"/stale.png"}};
  for(const image_kind of ["fallback","owner-directed prelaunch pack artwork"]){
    for(const size of ["thumbnail","detail"])assert.equal(storefront.retailPack({...m,retail:{...m.retail,image_kind}},"en",size).image,"");
  }
});
test("old guest carts and receipts reject the two withdrawn media revisions without changing other pack facts", () => {
  const revisions = [
    "1f067b15ccf829c237ba5518a60d1aee1152937b0145f91e6aadcb4da723ed90",
    "814936d0da3cf38bfd193d517332089664873a44636f242a99bd33a77fdc6ecd"
  ];
  const later = "a".repeat(64);
  for (const hash of [...revisions, later]) {
    const url = "/api/v1/medicine-images/one/content/?size=thumbnail&v=" + hash;
    const expected = hash === later ? url : "";
    const m = {...medicines[0],image_url:url,retail:{strength:{en:"500 mg"},pack:{en:"6 tablets"},thumbnail_url:url,detail_image_url:url,image_url:url}};
    for(const size of ["thumbnail","detail"]) {
      assert.deepEqual(storefront.retailPack(m,"en",size),{image:expected,strength:"500 mg",pack:"6 tablets"});
    }
    const archived = {sku:"MED-0015",name_en:"Saved name",strength:"500 mg",pack_size:"6 tablets",thumbnail_url:url};
    const saved = structuredClone(archived);
    const rendered = storefront.snapshotPack(archived,"en",{medicine_name:"Older name"});
    assert.deepEqual(rendered,{name:"Saved name",strength:"500 mg",form:"",pack:"6 tablets",image:expected});
    assert.deepEqual(archived,saved);
    assert.equal(storefront.excludedPackImage(undefined,url), hash !== later);
    assert.equal(storefront.retailPack({...m,retail:undefined,dosage_form:{name:"Tablet"},pack_size:"6 tablets"},"en").image,expected);
    assert.equal(storefront.excludedPackImage(undefined,url.replace("v=", "other=")), false);
  }
});

test("browse-only catalogue keeps exact pack links and rejects cart and Rx writes", async () => {
  const requests = [];
  const routes = [];
  const { AddToCart } = loadComponent("../components/AddToCart.tsx", {
    "@/lib/storefront-policy": { isOrderingOpen: () => false },
    react: { useState: value => [value, () => {}] },
    "next/link": { default: "a" },
    "./LocaleProvider": { useLocale: () => ({ locale: "en", t: key => textFor("en", key) }) },
    "next/navigation": { useRouter: () => ({ push: path => routes.push(path) }) },
    "@/lib/api": { apiFetch: async path => requests.push(path) }
  });
  for (const dispensing_status of ["non_prescription", "prescription", "unverified"]) {
    const medicine = { ...medicines[0], dispensing_status, in_stock: true, available_quantity: 2, price: "10" };
    const card = nodes(AddToCart({ medicine, openDetailsForPrescription: true }));
    assert.equal(card.find(node => node.type === "a").props.href, `/medicines/${medicine.id}`);
    assert.equal(card.some(node => node.type === "button"), false);
    const action = nodes(AddToCart({ medicine })).find(node => node.type === "button");
    assert.equal(action.props.disabled, true);
    await action.props.onClick();
  }
  assert.deepEqual(requests, []);
  assert.deepEqual(routes, []);
});

test("favorites request and render every saved pack in a shared family", async () => {
  const ids = ["sku-1", "sku-2"];
  const packs = ids.map(id => ({ id, family_code: "same-family" }));
  let data = null;
  let request;
  const { default: Favorites } = loadComponent("../app/favorites/page.tsx", {
    react: {
      useState: initial => initial === null ? [data, value => { data = value; }] : [initial, () => {}],
      useEffect: effect => effect()
    },
    "@/components/FavoritesProvider": { useFavorites: () => ({ ids }) },
    "@/components/LocaleProvider": { useLocale: () => ({ t: key => textFor("en", key) }) },
    "@/components/AuthStateProvider": { useAuthenticated: () => true },
    "@/components/MedicineCard": { MedicineCard: "pack" },
    "@/components/MedicineGrid": { MedicineGrid: "grid" },
    "@/lib/api": { apiFetch: async path => {
      request = new URL(path,"https://example.test/");
      return { results: [...packs, { id: "other" }] };
    } }
  });
  Favorites();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(request.searchParams.get("ids"), ids.join(","));
  assert.equal(request.searchParams.get("family_listing"), "false");
  const cards = nodes(Favorites()).filter(node => node.type === "pack");
  assert.deepEqual(cards.map(card => card.props.medicine), packs);
});
