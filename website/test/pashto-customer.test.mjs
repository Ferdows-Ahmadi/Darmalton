import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";
import { accountError, accountValidation } from "../lib/account-feedback.ts";
import { checkoutError } from "../lib/checkout-feedback.ts";
import { customerCopy, customerText } from "../lib/customer-copy.ts";
import * as locale from "../lib/locale.ts";
import * as storefront from "../lib/storefront.ts";
import { cmsText } from "../lib/cms-locale.ts";

const require = createRequire(import.meta.url);
function component(path, dependencies = {}) {
  const code = ts.transpileModule(readFileSync(new URL(path, import.meta.url), "utf8"), {
    compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS }
  }).outputText;
  const compiled = { exports: {} };
  const resolve = name => dependencies[name] ?? ({ "next/link": { default: "a" }, "@/lib/locale": locale, "@/lib/customer-copy": { customerText }, "@/lib/storefront": storefront }[name]) ?? (name.startsWith("react") ? require(name) : name.endsWith(".css") ? { default: {} } : {});
  new Function("require", "module", "exports", code)(resolve, compiled, compiled.exports);
  return compiled.exports;
}
function nodes(tree) {
  if (!tree || typeof tree !== "object") return [];
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  return [tree, ...nodes(tree.props?.children)];
}
function text(tree) {
  if (Array.isArray(tree)) return tree.map(text).join("");
  if (typeof tree === "string" || typeof tree === "number") return String(tree);
  return tree ? text(tree.props?.children) : "";
}
const failure = (message, status, fields) => Object.assign(new Error(message), { status, fields });

test("notification cards change language while retaining their account destination", () => {
  const item = { id: "notice", title: "سفارش", message: "وضعیت سفارش", title_en: "Order",
    message_en: "Order status changed", order_id: "order", created_at: "2026-09-01T09:00:00Z" };
  for (const language of ["en", "fa-AF"]) {
    const { default: page } = component("../app/notifications/page.tsx", {
      react: { useState: initial => [initial === null ? [item] : initial, () => {}], useCallback: fn => fn, useEffect: () => {} },
      "next/navigation": { useRouter: () => ({}) },
      "@/components/AuthStateProvider": { useAuthenticated: () => true },
      "@/components/LocaleProvider": { useLocale: () => ({ locale: language, t: key => locale.textFor(language, key) }) },
    });
    const card = nodes(page()).find(node => node.props.href === "/account/orders/order");
    assert.ok(card);
    assert.ok(text(card).includes(language === "en" ? item.message_en : item.message));
    assert.ok(!text(card).includes(language === "en" ? item.message : item.message_en));
  }
});

test("Pashto history timestamps avoid English ICU fallback and preserve Dari and English formatting", () => {
  const value = "2026-09-20T15:42:30Z";
  const options = { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" };
  assert.equal(locale.formatDateTime(value, "ps-AF", options), "۲۰/۰۹/۲۰۲۶, ۱۵:۴۲");
  assert.equal(locale.formatDateTime(value, "ps-AF", { timeZone: "UTC" }), "۲۰/۰۹/۲۰۲۶, ۱۵:۴۲:۳۰");
  for (const language of ["fa-AF", "en"]) {
    assert.equal(locale.formatDateTime(value, language, options), new Date(value).toLocaleString(language, options));
  }
});

test("Pashto account, upload and checkout feedback never passes through unknown server text", () => {
  const fallback = locale.textFor("ps-AF", "connection");
  for (const status of [undefined, 400, 401, 403, 404, 413, 422, 429, 500]) {
    for (const message of ["PRIVATE_TRACE", "خطای داخلی PRIVATE_TRACE", "Please correct the highlighted fields."]) {
      for (const map of [accountError, checkoutError]) {
        const result = map(failure(message, status), "ps-AF", fallback);
        assert.doesNotMatch(result, /PRIVATE_TRACE|Please correct|خطای داخلی/);
        assert.match(result, /[\u0600-\u06ff]/);
      }
    }
  }
  assert.equal(accountError(failure("The selected prescription has expired.", 400), "ps-AF", fallback), "د ټاکل شوې نسخې اعتبار پای ته رسېدلی دی.");
  assert.match(checkoutError(failure("Insufficient stock for PRIVATE_MEDICINE.", 400), "ps-AF", fallback), /موجودي/);
  assert.match(checkoutError(failure("Validation", 400, { recipient_phone: ["Invalid"] }), "ps-AF", fallback), /شمېره/);
  assert.equal(accountValidation({ valueMissing: true }, "ps-AF"), "دا برخه بشپړه کړئ.");
  assert.equal(accountValidation({ valueMissing: true }, "fa-AF"), "این بخش را تکمیل کنید.");
});

test("extracted customer literals preserve Dari exactly and have nonempty Pashto counterparts", () => {
  for (const [dari, pashto] of Object.entries(customerCopy)) {
    assert.equal(customerText("fa-AF", dari), dari);
    assert.equal(customerText("ps-AF", dari), pashto);
    assert.ok(pashto.trim());
  }
});

test("product locales share exact structure, SKU routes, stock, price and original data", () => {
  const { ProductDetail } = component("../components/ProductDetail.tsx");
  const medicine = { id: "unit-only", sku: "SKU-5", brand_name: "Original Brand", dosage_form: { name: "Tablet", name_dari: "تابلیت", name_pashto: "ګولۍ" }, strength: "5mg", pack_size: "20 tablets", price: "100", available_quantity: 5, in_stock: true, description_dari: "اصل معلومات", description_pashto: "اصلي معلومات" };
  const variants = [medicine, { ...medicine, id: "unit-only-10", strength: "10mg" }];
  const input = JSON.stringify({ medicine, variants });
  const fa = ProductDetail({ medicine, variants, locale: "fa-AF" });
  const ps = ProductDetail({ medicine, variants, locale: "ps-AF" });
  const structure = tree => nodes(tree).map(n => ({ type: n.type, href: n.props.href, className: n.props.className, medicine: n.props.medicine, width: n.props.width, height: n.props.height, current: n.props["aria-current"] }));
  assert.deepEqual(structure(ps), structure(fa));
  assert.equal(JSON.stringify({ medicine, variants }), input);
  assert.match(text(fa), /معلومات محصول.*اصل معلومات/);
  assert.match(text(ps), /د توکي معلومات.*اصلي معلومات/);
  assert.match(text(ps), /SKU-5/);
  assert.doesNotMatch(text(ps), /قیمت فعلی|تولیدکننده|الزامی است/);
  assert.equal(cmsText("Original English", "اصل دری", "ps-AF"), "Original English");
});

test("detail loads the complete family for the selected SKU and only renders choices for multiple variants", async () => {
  const { ProductDetail } = component("../components/ProductDetail.tsx", {
    "./MedicineMedia": { MedicineMedia: "medicine-image" },
    "./ProductPurchase": { ProductPurchase: "purchase" }
  });
  const variants = Array.from({ length: 65 }, (_, index) => ({
    id: `pack-${index}`, family_code: "same-family", sku: `SKU-${index}`, brand_name: "Example",
    strength: `${index + 1} mg`, pack_size: `${index + 1} tablets`, dosage_form: { name: "Tablet" },
    price: String(index + 100), in_stock: index % 2 === 0, available_quantity: index % 2 === 0 ? 2 : 0,
    prescription_required: index % 2 === 0, image_url: `/pack-${index}.png`
  }));
  const selected = variants[64];
  variants[63] = { ...variants[63], strength: selected.strength, pack_size: selected.pack_size,
    dosage_form: { name: "Capsule" } };
  let members = variants;
  let embedded = false;
  let familyQueries = 0;
  const { default: page } = component("../app/medicines/[id]/page.tsx", {
    "@/components/ProductDetail": { ProductDetail },
    "@/lib/server-locale": { serverLocale: () => "en" },
    "@/lib/server-api": { publicApi: async path => {
      if (path === `medicines/${selected.id}/?include_variants=true`) {
        return embedded ? { ...selected, family_variants: members } : selected;
      }
      familyQueries++;
      const url = new URL(path, "https://example.test/");
      assert.equal(url.pathname, "/medicines/");
      assert.equal(url.searchParams.get("family_code"), selected.family_code);
      assert.equal(url.searchParams.get("include_variants"), "true");
      assert.equal(url.searchParams.get("family_listing"), "true");
      return { count: 1, results: [{ ...members[0], family_variants: members }] };
    } }
  });
  async function render() {
    const detail = await page({ params: Promise.resolve({ id: selected.id }) });
    const elements = nodes(detail.type(detail.props));
    assert.deepEqual(elements.find(element => element.type === "purchase").props.medicine, selected);
    assert.equal(elements.find(element => element.type === "medicine-image").props.imageUrl, selected.image_url);
    assert.ok(elements.some(element => element.type === "strong" && text(element) === "164 AFN"));
    return elements;
  }
  const options = elements => elements.filter(element => element.props.href?.startsWith("/medicines/"));
  const choices = options(await render());
  assert.deepEqual(choices.map(element => element.props.href), variants.map(variant => `/medicines/${variant.id}`));
  assert.equal(choices.find(element => element.props["aria-current"]).props.href, "/medicines/pack-64");
  assert.match(text(choices[63]), /Capsule.*SKU-63/);
  assert.match(text(choices[64]), /Tablet.*SKU-64/);
  assert.doesNotMatch(text(choices[0]), /SKU-/);
  embedded = true;
  assert.deepEqual(options(await render()).map(element => element.props.href), choices.map(element => element.props.href));
  members = [selected];
  const single = await render();
  assert.equal(options(single).length, 0);
  assert.ok(single.some(element => element.type === "dd" && text(element) === "65 mg"));
  assert.ok(single.some(element => element.type === "dd" && text(element) === "65 tablets"));
  assert.equal(familyQueries, 1);
});

test("Pashto profile save keeps the existing API language preference instead of sending unsupported ps-AF", async () => {
  for (const language of ["ps-AF", "fa-AF", "en"]) {
    const requests = [];
    let state = 0;
    const { ProfileEditor } = component("../components/ProfileEditor.tsx", {
      "./useFormFeedback": { useFormFeedback: () => ({ props: () => ({}), message: () => null, clear: () => {} }) },
      react: { useState: () => [[{ first_name: "", last_name: "", email: "", phone: "" }, () => {}], [false, () => {}], ["", () => {}]][state++], useEffect: () => {} },
      "./LocaleProvider": { useLocale: () => ({ locale: language, t: key => locale.textFor(language, key) }) },
      "next/navigation": { useRouter: () => ({}) },
      "@/lib/api": { apiFetch: async (path, options) => { requests.push(JSON.parse(options.body)); return {}; } }
    });
    const original = globalThis.FormData;
    globalThis.FormData = class { entries() { return [["first_name", "Unit"], ["last_name", "Test"]]; } };
    try { await nodes(ProfileEditor()).find(n => n.type === "form").props.onSubmit({ preventDefault() {}, currentTarget: {} }); }
    finally { globalThis.FormData = original; }
    assert.equal(requests.length, 1);
    assert.equal(requests[0].preferred_language, language === "ps-AF" ? undefined : language === "fa-AF" ? "fa" : "en");
  }
});
