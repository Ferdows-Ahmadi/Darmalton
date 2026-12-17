import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");

const addressBook = read("../components/AddressBook.tsx");
const addressEditor = read("../components/AddressEditor.tsx");
const infoPage = read("../components/StaticInfoPage.tsx");
const appPage = read("../app/app/page.tsx");
const medicineDetail = read("../components/ProductDetail.tsx");
const polish = read("../app/polish.css");

test("saved-address empty state points to the address form", () => {
  assert.match(addressBook, /actionHref="\/account\/addresses\/new"/);
  assert.match(addressBook, /actionLabel="newAddress"/);
});

test("geolocation asks for contextual permission before browser access", () => {
  assert.match(addressEditor, /setLocationPrompt\(true\)/);
  assert.match(addressEditor, /role="dialog"/);
  assert.match(addressEditor, /navigator\.geolocation\.getCurrentPosition/);
  assert.match(addressEditor, /locationCopy\.denied/);
});

test("information routes use distinct help, faq, and about compositions", () => {
  assert.match(infoPage, /variant === "faq"/);
  assert.match(infoPage, /<details/);
  assert.match(infoPage, /info-page-\$\{variant\}/);
  assert.match(infoPage, /variant === "help"/);
  assert.match(infoPage, /"about" \| "help" \| "faq"/);
});

test("app promotion uses both actual Flutter captures and exposes no distribution link", () => {
  const promotion = read("../components/home/AppPromotion.tsx");
  assert.match(appPage, /<AppPromotion .*standalone/);
  assert.match(promotion, /\["prescriptions",\s*"home"\]/);
  for (const name of ["home","prescriptions"]) {
    const file = readFileSync(new URL(`../public/shop/app-${name}.webp`, import.meta.url));
    assert.equal(file.subarray(8,12).toString(),"WEBP");
    assert.ok(file.length>10000);
  }
  assert.match(promotion, /Android/);
  assert.match(promotion, /iOS/);
  assert.doesNotMatch(promotion+appPage+read("../lib/static-pages.ts"), /\.apk|play\.google|apps\.apple|\/downloads\//i);
});

test("localized product pages do not expose untranslated descriptions", () => {
  assert.match(medicineDetail, /locale === "en" \? medicine\.description : locale === "ps-AF" \? medicine\.description_pashto \|\| medicine\.description_dari : medicine\.description_dari/);
  assert.doesNotMatch(medicineDetail, /description_pashto \|\| medicine\.description\s*[:)]/);
});

test("mobile account navigation stays scrollable without a visible scrollbar", () => {
  assert.match(polish, /\.account-nav\{position:static;scrollbar-width:none\}/);
  assert.match(polish, /\.account-nav::\-webkit-scrollbar\{display:none\}/);
});
