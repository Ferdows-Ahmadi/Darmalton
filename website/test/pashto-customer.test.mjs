import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";
import { accountError, accountValidation } from "../lib/account-feedback.ts";
import { checkoutError } from "../lib/checkout-feedback.ts";
import { customerCopy, customerText } from "../lib/customer-copy.ts";
import * as locale from "../lib/locale.ts";
import * as seo from "../lib/seo.ts";
import * as pagePolicy from "../lib/page-policy.ts";
import * as illustrations from "../lib/pack-illustration.ts";
import * as storefront from "../lib/storefront.ts";
import { cmsText } from "../lib/cms-locale.ts";

const require = createRequire(import.meta.url);
function component(path, dependencies = {}) {
  const code = ts.transpileModule(readFileSync(new URL(path, import.meta.url), "utf8"), {
    compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2017 }
  }).outputText;
  const compiled = { exports: {} };
  const resolve = name => dependencies[name] ?? ({ "next/link": { default: "a" }, "@/lib/locale": locale, "@/lib/customer-copy": { customerText }, "@/lib/pack-illustration": illustrations, "@/lib/storefront": storefront }[name]) ?? (name.startsWith("react") ? require(name) : name.endsWith(".css") ? { default: {} } : {});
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
  const { ProductDetail } = component("../components/ProductDetail.tsx", {
    "@/lib/storefront-policy": { isOrderingOpen: () => false }
  });
  const medicine = { id: "unit-only", sku: "SKU-5", brand_name: "Original Brand", dosage_form: { name: "Tablet", name_dari: "تابلیت", name_pashto: "ګولۍ" }, strength: "5mg", pack_size: "20 tablets", price: "100", available_quantity: 5, in_stock: true, description_dari: "اصل معلومات", description_pashto: "اصلي معلومات" };
  const variants = [medicine, { ...medicine, id: "unit-only-10", strength: "10mg" }];
  const input = JSON.stringify({ medicine, variants });
  for (const [locale, label] of [["en", "In stock at pharmacy"], ["fa-AF", "موجود"], ["ps-AF", "په درملتون کې شته"]]) {
    const reported = { ...medicine, in_stock: false, pharmacy_in_stock: true, available_quantity: 0, price: null };
    const detail = ProductDetail({ medicine: reported, variants: [reported], locale });
    const badge = nodes(detail).find(node => node.props["data-available"] === true);
    assert.equal(text(badge).trim(), label);
  }
  const fa = ProductDetail({ medicine, variants, locale: "fa-AF" });
  const ps = ProductDetail({ medicine, variants, locale: "ps-AF" });
  const structure = tree => nodes(tree).map(n => ({ type: n.type, href: n.props.href, className: n.props.className, medicine: n.props.medicine, width: n.props.width, height: n.props.height, current: n.props["aria-current"] }));
  assert.deepEqual(structure(ps), structure(fa));
  assert.equal(JSON.stringify({ medicine, variants }), input);
  assert.match(text(fa), /معلومات محصول.*اصل معلومات/);
  assert.match(text(ps), /د توکي معلومات.*اصلي معلومات/);
  assert.match(text(ps), /SKU-5/);
  assert.doesNotMatch(text(ps), /بې نسخې/);
  assert.doesNotMatch(text(fa), /بدون نسخه/);
  assert.doesNotMatch(text(ProductDetail({ medicine, variants, locale: "en" })), /No prescription required/);
  assert.doesNotMatch(text(ps), /قیمت فعلی|تولیدکننده|الزامی است/);
  assert.equal(cmsText("Original English", "اصل دری", "ps-AF"), "Original English");
});

test("detail loads the complete family for the selected SKU and only renders choices for multiple variants", async () => {
  const { ProductDetail } = component("../components/ProductDetail.tsx", {
    "./MedicineMedia": { MedicineMedia: "medicine-image" },
    "@/lib/storefront-policy": { isOrderingOpen: () => false },
    "./ProductPurchase": { ProductPurchase: "purchase" }
  });
  const variants = Array.from({ length: 65 }, (_, index) => ({
    id: `00000000-0000-0000-0000-${String(index).padStart(12, "0")}`, family_code: "same-family", sku: `SKU-${index}`, brand_name: "Example",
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
    "@/lib/seo": seo,
    "@/lib/page-policy": pagePolicy,
    "next/headers": { headers: async () => new Headers() },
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
    const rendered = await page({ params: Promise.resolve({ id: selected.id }) });
    const detail = nodes(rendered).find(node => node.type === ProductDetail);
    assert.ok(detail);
    const elements = nodes(detail.type(detail.props));
    assert.deepEqual(elements.find(element => element.type === "purchase").props.medicine, selected);
    assert.equal(elements.find(element => element.type === "medicine-image").props.imageUrl, selected.image_url);
    assert.ok(elements.some(element => element.type === "strong" && text(element) === "164 AFN"));
    return elements;
  }
  const options = elements => elements.filter(element => element.props.href?.startsWith("/medicines/"));
  const choices = options(await render());
  assert.deepEqual(choices.map(element => element.props.href), variants.map(variant => `/medicines/${variant.id}`));
  assert.equal(choices.find(element => element.props["aria-current"]).props.href, `/medicines/${selected.id}`);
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

test("a temporary API outage or rate limit never becomes a missing product", async () => {
  class PublicApiError extends Error {
    constructor(status) { super("unavailable"); this.status = status; }
  }
  for (const status of [403, 404, 429, 502, 503, 504]) {
    const failure = new PublicApiError(status);
    failure.retryAfter = 12;
    const missing = new Error("notFound");
    const { default: page, generateMetadata } = component("../app/medicines/[id]/page.tsx", {
      "@/components/CatalogueRetry": { CatalogueRetry: "retry" },
      "next/navigation": { notFound: () => { throw missing; } },
      "@/lib/page-policy": pagePolicy,
      "@/lib/server-locale": { serverLocale: () => "en" },
      "@/lib/server-api": { PublicApiError, publicApi: async () => { throw failure; } }
    });
    const props = { params: Promise.resolve({ id: "00000000-0000-0000-0000-000000000064" }) };
    if (status === 404 || status === 403) {
      await assert.rejects(page(props), error => error === (status === 404 ? missing : failure));
    } else {
      const rendered = await page(props);
      assert.equal(rendered.type, "retry");
      assert.equal(rendered.props.retryAfter, 12);
      assert.deepEqual(await generateMetadata(props), { robots: { index: false, follow: false } });
    }
  }
});

test("Pashto navigation and dosage labels use exact supplied names ahead of fallbacks", () => {
  const category = { slug: "antibiotics", name: "Antibiotics", name_dari: "انتی بیوتیک ها" };
  assert.equal(storefront.categoryName(category, "ps-AF"), "انټي بیوټیکونه");
  assert.equal(storefront.categoryName({ ...category, name_pashto: "Custom" }, "ps-AF"), "Custom");
  assert.equal(storefront.categoryName({ ...category, slug: "unknown" }, "ps-AF"), category.name_dari);
  const row = { dosage_form: { name: "Tablet", name_pashto: "ګولۍ", name_dari: "قرص" },
    retail: { form: { en: "Tablet", ps: "Tablet", fa: "تابلیت" } } };
  assert.equal(storefront.retailFormName(row, "ps-AF"), "ګولۍ");
  assert.equal(storefront.retailFormName(row, "fa-AF"), "تابلیت");
  assert.equal(storefront.retailFormName(row, "en"), "Tablet");
  row.retail.form.ps = "Film-coated tablet";
  assert.equal(storefront.retailFormName(row, "ps-AF"), row.retail.form.ps);
});

test("catalogue retry starts a fresh request and waits for the server rate limit", () => {
  let refreshed = 0;
  for (const [language, delay, pending] of [["ps-AF", 15, false], ["fa-AF", 0, true], ["en", 0, false]]) {
    const { CatalogueRetry } = component("../components/CatalogueRetry.tsx", {
      react: { useEffect() {}, useTransition: () => [pending, fn => fn()], useState: value => [value, () => {}] },
      "next/navigation": { useRouter: () => ({ refresh: () => refreshed++ }) },
      "./LocaleProvider": { useLocale: () => ({ locale: language, t: key => locale.textFor(language, key) }) }
    });
    const button = nodes(CatalogueRetry({retryAfter:delay})).find(n => n.type === "button");
    assert.equal(button.props.disabled, pending || delay > 0);
    if (delay) assert.match(text(button), /۱۵/);
    if (!button.props.disabled) button.props.onClick();
  }
  assert.equal(refreshed, 1);
});

test("public GETs respect Retry-After, bound body reads and never automatically repeat a 429", async () => {
  const original = globalThis.fetch;
  const { publicApi, PublicApiError } = component("../lib/server-api.ts", {
    "next/headers": { headers: async () => new Headers() },
    "./request-policy": { ingressHeaders: () => ({}) },
    "./normalize-backend-payload": { normalizeBackendPayload: value => value }
  });
  let calls = 0;
  try {
    globalThis.fetch = async (_, init) => {
      calls++;
      assert.equal(init.cache, "no-store");
      assert.ok(init.signal instanceof AbortSignal);
      return new Response(null, { status: 429, headers: { "Retry-After": "7" } });
    };
    await assert.rejects(publicApi("medicines/"), error =>
      error instanceof PublicApiError && error.status === 429 && error.retryAfter === 7);
    assert.equal(calls, 1);
    globalThis.fetch = async () => new Response("invalid JSON");
    await assert.rejects(publicApi("medicines/"), error => error instanceof PublicApiError && error.status === 502);
    globalThis.fetch = async () => { throw new TypeError("network"); };
    await assert.rejects(publicApi("medicines/"), error => error instanceof PublicApiError && error.status === 502);
  } finally {
    globalThis.fetch = original;
  }
});
