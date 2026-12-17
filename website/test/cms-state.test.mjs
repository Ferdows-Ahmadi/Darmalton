import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { cmsText } from "../lib/cms-locale.ts";
import { textFor } from "../lib/locale.ts";
import { createRequire } from "node:module";
import ts from "typescript";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";

// Render the real TSX components with only framework/context boundaries stubbed.
const require = createRequire(import.meta.url);
function loadComponent(path, dependencies = {}) {
  const source = readFileSync(new URL(path, import.meta.url), "utf8");
  const compiled = ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS } }).outputText;
  const compiledModule = { exports: {} };
  const dependency = name => {
    if (name in dependencies) return dependencies[name];
    if (name.endsWith("LocaleProvider")) return { useLocale: () => ({ locale: "fa-AF", t: key => textFor("fa-AF", key) }) };
    if (name.endsWith(".css")) return { default: new Proxy({}, { get: (_, key) => String(key) }) };
    if (name === "next/link") return { default: ({ children, ...props }) => React.createElement("a", props, children) };
    return require(name);
  };
  new Function("require", "module", "exports", compiled)(dependency, compiledModule, compiledModule.exports);
  return compiledModule.exports;
}

test("CMS selects real Dari fields and preserves source fallback without translation", () => {
  assert.equal(cmsText("Original source", "متن اصلی", "fa-AF"), "متن اصلی");
  assert.equal(cmsText("Original source", "", "fa-AF"), "Original source");
  assert.equal(cmsText("", "", "fa-AF"), "");
  assert.equal(cmsText("Source", "متن", "en"), "Source");
  // Schema has no Pashto fields; this is explicitly a source fallback, not Pashto content.
  assert.equal(cmsText("Source", "متن", "ps-AF"), "Source");
});

test("Dari missing-content and loading UI have distinct localized messages", () => {
  const keys = ["notFound", "missingArticle", "missingCms", "loading", "retry", "generalError"];
  const labels = keys.map(key => textFor("fa-AF", key));
  assert.equal(new Set(labels).size, keys.length);
  for (const label of labels) { assert.match(label, /[\u0600-\u06ff]/); assert.doesNotMatch(label, /[A-Za-z]/); }
});

test("announcement titles, bodies and links follow the selected language", () => {
  const { PublicAnnouncements } = loadComponent("../components/PublicAnnouncements.tsx", {
    "@/lib/cms-locale": { cmsText },
    "./CmsActionLink": { CmsActionLink: ({ label, href }) => React.createElement("a", { href }, label) }
  });
  const item = { id: "notice", level: "info", title: "Delivery", title_dari: "تحویل",
    body: "Order updates", body_dari: "خبرهای سفارش", action_url: "/help", action_label: "Open", action_label_dari: "باز کنید" };
  const render = locale => renderToStaticMarkup(React.createElement(PublicAnnouncements, { locale, announcements: [item] }));
  assert.match(render("en"), /Delivery.*Order updates.*Open/);
  assert.match(render("fa-AF"), /تحویل.*خبرهای سفارش.*باز کنید/);
});

test("device favorites persist each exact SKU and notify other subscribers", () => {
  const previous = globalThis.window;
  const browser = new EventTarget();
  const storage = new Map();
  browser.localStorage = { getItem: key => storage.get(key) ?? null, setItem: (key, value) => storage.set(key, value) };
  globalThis.window = browser;
  try {
    const reload = () => loadComponent("../lib/favorites.ts", {});
    let store = reload();
    assert.deepEqual(store.readGuest(), []);
    let events = 0;
    const handler = () => events++;
    browser.addEventListener(store.guestKey, handler);
    store.toggleGuest("pack-a");
    store.toggleGuest("pack-b");
    assert.deepEqual(store.readGuest(), ["pack-a", "pack-b"]);
    store = reload();
    assert.deepEqual(store.readGuest(), ["pack-a", "pack-b"]);
    store.toggleGuest("pack-a");
    assert.deepEqual(store.readGuest(), ["pack-b"]);
    assert.equal(events, 3);
    browser.removeEventListener(store.guestKey, handler);
    store.toggleGuest("pack-b");
    assert.equal(events, 3);
    assert.deepEqual(store.readGuest(), []);
  } finally {
    if (previous === undefined) delete globalThis.window;
    else globalThis.window = previous;
  }
});

test("error boundary passes retry without rendering raw error data; Shop reuses localized loading", () => {
  const error = readFileSync(new URL("../app/error.tsx", import.meta.url), "utf8");
  assert.match(error, /retry=\{reset\}/);
  assert.doesNotMatch(error, /error\.(message|stack|digest)/);
  const loading = readFileSync(new URL("../app/loading.tsx", import.meta.url), "utf8");
  assert.match(loading, /aria-label=\{t\("loading"\)\}/);
  assert.match(loading, /aria-hidden="true"/);
  assert.match(readFileSync(new URL("../app/shop/loading.tsx", import.meta.url), "utf8"), /export \{ default \} from "\.\.\/loading"/);
});

test("real error component renders safe Dari feedback and its button invokes the supplied reset", () => {
  const { ApplicationState } = loadComponent("../components/ApplicationState.tsx");
  const { default: ErrorBoundary } = loadComponent("../app/error.tsx", { "@/components/ApplicationState": { ApplicationState } });
  let resets = 0;
  const reset = () => { resets++; };
  const html = renderToStaticMarkup(React.createElement(ErrorBoundary, { error: new Error("PRIVATE_DEBUG_SENTINEL"), reset }));
  assert.match(html, /role="alert"/);
  assert.match(html, /مشکلی پیش آمد/);
  assert.match(html, /کوشش دوباره/);
  assert.doesNotMatch(html, /PRIVATE_DEBUG_SENTINEL/);
  const state = ApplicationState({ title: "generalError", body: "connection", retry: reset });
  const button = state.props.children.props.children.find(child => child?.type === "button");
  button.props.onClick();
  assert.equal(resets, 1);
});

test("real loading component exposes a Dari status and hides decorative skeletons", () => {
  const grid = loadComponent("../components/MedicineGrid.tsx");
  const { default: Loading } = loadComponent("../app/loading.tsx", { "@/components/MedicineGrid": grid });
  const html = renderToStaticMarkup(React.createElement(Loading));
  assert.match(html, /role="status" aria-label="در حال بارگذاری…"/);
  assert.match(html, /aria-hidden="true"/);
  assert.match(html, /data-medicine-grid/);
  assert.doesNotMatch(html, /aria-label="Loading"/);
});

function infoPages(open) {
  return loadComponent("../lib/static-pages.ts", {
    "./storefront-policy": { isOrderingOpen: () => open }
  }).staticPages;
}

test("closed storefront help explains browsing and keeps only history and help actions", () => {
  const pages = infoPages(false);
  const localeApi = require("../lib/locale.ts");
  for (const locale of ["en", "fa-AF", "ps-AF"]) {
    const { StaticInfoPage } = loadComponent("../components/StaticInfoPage.tsx", {
      "./LocaleProvider": { useLocale: () => ({ locale, t: key => textFor(locale, key) }) },
      "@/lib/locale": localeApi
    });
    for (const [name, page] of Object.entries(pages)) {
      const variant = ["faq", "help", "about"].includes(name) ? name : "document";
      const html = renderToStaticMarkup(React.createElement(StaticInfoPage, { ...page, variant }));
      assert.doesNotMatch(html, /\/prescriptions\/upload|\/checkout|\.apk|local environment|Add an available|Upload prescription/);
      assert.match(html, /<h1>.+<\/h1>/);
      if (name === "faq") assert.match(html, /<details open/);
      if (name === "help") assert.match(html, /href="\/shop"/);
      if (name === "prescriptionHelp") {
        assert.match(html, /href="\/account\/prescriptions"/);
        assert.match(html, /unavailable|فعلاً ممکن نیست|نه شئ پورته کولای/);
      }
    }
  }
  assert.equal(pages.contact.action.href, "/account/support");
  assert.equal(pages.delivery.action.href, "/account/orders");
  assert.equal(pages.reset.action.href, "/forgot-password");
  assert.equal(infoPages(true).prescriptionHelp.action.href, "/prescriptions/upload");
});

test("CMS buttons keep catalogue links, reject distribution and external targets and respect intake policy", () => {
  for (const open of [false, true]) {
    const { CmsActionLink } = loadComponent("../components/CmsActionLink.tsx", {
      "@/lib/page-policy": require("../lib/page-policy.ts"),
      "@/lib/storefront-policy": { isOrderingOpen: () => open }
    });
    const button = href => renderToStaticMarkup(React.createElement(CmsActionLink, { href, label: "Go" }));
    for (const path of ["/shop?q=example", "/categories/skin", "/app", "/help", "/health/story", "/about/"]) {
      assert.ok(button(path).includes('href="' + path + '"'));
    }
    for (const path of ["//outside.test", "https://outside.test/", "javascript:alert()", "/\\outside.test", "/staff", "/downloads/app.apk", "/app.apk", "/pages/../downloads"]) {
      assert.equal(button(path), "");
    }
    for (const path of ["/checkout", "/checkout/login/", "/cart?step=2", "/prescriptions/upload/"]) {
      assert.equal(button(path).length > 0, open);
    }
  }
});

test("contact fallback keeps configured E.164 landlines and legacy Afghan mobiles only", async () => {
  const pages = infoPages(false);
  async function contact(phone) {
    const { default: ContactPage } = loadComponent("../app/contact/page.tsx", {
      "@/lib/seo": {}, "@/components/CmsInfoPage": {}, "@/components/StaticInfoPage": { StaticInfoPage: () => null },
      "@/lib/public-cms": { publicContentPage: async () => null }, "@/lib/server-locale": { serverLocale: async () => "en" },
      "@/lib/static-pages": { staticPages: pages },
      "@/lib/server-api": { publicApi: async path => {
        if (phone === undefined) throw new Error("unavailable");
        return path === "support/channels/" ? { phone } : {};
      } }
    });
    return (await ContactPage()).props.phone;
  }
  for (const phone of [
    undefined, null, "", "   ", 93700123456, "javascript:", "+93 700 123 456;ext=1",
    "tel:123", "+1 123 2345", "+012345678", "+1234567", "+1234567890123456",
    "+93201234567\nsms:1", "0201234567"
  ]) {
    assert.equal(await contact(phone), undefined);
  }
  for (const phone of ["+93201234567", "+12025550123", "+12345678", "+123456789012345"]) {
    assert.equal(await contact(phone), phone);
  }
  for (const phone of ["0700 123 456", "+93 700 123 456", "0093 700 123 456"]) {
    assert.equal(await contact(phone), "+93700123456");
  }
});

test("published contact content retains the configured landline and survives unavailable channels", async () => {
  const cms = loadComponent("../components/CmsInfoPage.tsx", {
    "./CmsImage": {}, "./InfoPage": { InfoPage: ({children}) => children },
    "@/lib/cms-locale": { cmsText }
  });
  async function render(phone) {
    const { default: Contact } = loadComponent("../app/contact/page.tsx", {
      "@/lib/seo": {}, "@/components/CmsInfoPage": cms, "@/components/StaticInfoPage": {},
      "@/lib/public-cms": { publicContentPage: async () => ({
        title: "Contact", title_dari: "", body: "Published contact", body_dari: "",
        summary: "", summary_dari: ""
      }) },
      "@/lib/server-locale": { serverLocale: async () => "en" },
      "@/lib/static-pages": { staticPages: infoPages(false) },
      "@/lib/server-api": { publicApi: async () => {
        if (phone === undefined) throw new Error("unavailable");
        return {phone};
      } }
    });
    return renderToStaticMarkup(await Contact());
  }
  assert.match(await render("+93201234567"), /Published contact.*href="tel:\+93201234567"/);
  for (const phone of [undefined, "", "+000000000", "javascript:"]) {
    const html = await render(phone);
    assert.match(html, /Published contact/);
    assert.doesNotMatch(html, /tel:/);
  }
});
