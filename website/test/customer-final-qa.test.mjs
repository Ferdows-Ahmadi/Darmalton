import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";
import { checkoutError } from "../lib/checkout-feedback.ts";
import { textFor } from "../lib/locale.ts";
import * as display from "../lib/locale.ts";
import { accountError } from "../lib/account-feedback.ts";
import { customerText } from "../lib/customer-copy.ts";
import { loginPath } from "../lib/auth-navigation.ts";
import * as storefront from "../lib/storefront.ts";
import * as prescriptionSelection from "../lib/prescription-selection.ts";

const require = createRequire(import.meta.url);
function component(path, dependencies) {
  const compiled = ts.transpileModule(readFileSync(new URL(path, import.meta.url), "utf8"), {
    compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS }
  }).outputText;
  const compiledModule = { exports: {} };
  dependencies = { "@/lib/storefront-policy": { isOrderingOpen: () => true }, ...dependencies };
  const dependency = name => name === "@/lib/design-copy" ? {words:(l,e,f,p)=>l==="en"?e:l==="fa-AF"?f:p} : name === "@/components/FavoritesProvider" ? {useFavorites:()=>({ids:[]})} : name in dependencies ? dependencies[name] : name === "@/lib/storefront" ? storefront : name.startsWith("react") ? require(name) : name.endsWith(".css") ? { default: {} } : {};
  new Function("require", "module", "exports", compiled)(dependency, compiledModule, compiledModule.exports);
  return compiledModule.exports;
}
const locale = { useLocale: () => ({ locale: "fa-AF", t: key => textFor("fa-AF", key) }) };
class ApiError extends Error { constructor(status, message) { super(message); this.status = status; } }
const medicine = { id: "local-test", brand_name: "Original medicine", brand_name_dari: "", brand_name_pashto: "", strength: "5mg", pack_size: "20", available_quantity: 5, in_stock: true, price: "70", prescription_required: false };
function elements(tree) {
  if (!tree || typeof tree !== "object") return [];
  if (Array.isArray(tree)) return tree.flatMap(elements);
  return [tree, ...elements(tree.props?.children)];
}

test("real AddToCart failure handler localizes server errors without exposing backend text", async () => {
  const messages = [], routes = [];
  let state = 0;
  const { AddToCart } = component("../components/AddToCart.tsx", {
    react: { useState: () => ++state === 1 ? [false, () => {}] : ["", value => messages.push(value)] },
    "./LocaleProvider": locale,
    "next/navigation": { useRouter: () => ({ push: path => routes.push(path) }) },
    "@/lib/api": { ApiError, apiFetch: async () => { throw new ApiError(500, "PRIVATE_DEBUG_SENTINEL"); } },
    "@/lib/checkout-feedback": { checkoutError }
  });
  const tree = AddToCart({ medicine });
  await elements(tree).find(node => node.type === "button").props.onClick();
  assert.match(messages.at(-1), /موقتاً/);
  assert.doesNotMatch(messages.at(-1), /PRIVATE_DEBUG_SENTINEL/);
  assert.deepEqual(routes, []);
});

test("real AddToCart retains guest fallback and Rx routing", async () => {
  const routes = [], additions = [], requests = [];
  const { AddToCart } = component("../components/AddToCart.tsx", {
    react: { useState: initial => [initial, () => {}] },
    "./LocaleProvider": locale,
    "next/navigation": { useRouter: () => ({ push: path => routes.push(path) }) },
    "@/lib/api": { ApiError, apiFetch: async (_path, options) => { requests.push(JSON.parse(options.body)); throw new ApiError(401, "Unauthorized"); } },
    "@/lib/guest-cart": { addGuestCartItem: item => additions.push(item) },
    "@/lib/checkout-feedback": { checkoutError }
  });
  for (const variant of [medicine, { ...medicine, id: "local-rx", prescription_required: true },
    { ...medicine, id: "at-pharmacy", pharmacy_in_stock: true, in_stock: false, available_quantity: 0 },
    { ...medicine, id: "sold-out", in_stock: false }, { ...medicine, id: "unpriced", price: null }]) {
    const button = elements(AddToCart({ medicine: variant })).find(node => node.type === "button");
    assert.equal(button.props.disabled, !variant.in_stock || variant.price === null);
    if (variant.pharmacy_in_stock) assert.equal(button.props.children, textFor("fa-AF", "unavailableOnline"));
    if (variant.price === null) assert.equal(button.props.children, textFor("fa-AF", "noPrice"));
    await button.props.onClick();
  }
  assert.deepEqual(requests, [{ medicine_id: medicine.id, quantity: 1 }]);
  assert.deepEqual(additions, [medicine]);
  assert.deepEqual(routes, ["/cart", "/prescriptions/upload?medicineId=local-rx"]);
});

test("real authenticated cart update and remove handlers suppress raw request failures", async () => {
  const messages = [], requests = [];
  const cart = { item_count: 1, subtotal: "100", items: [{ id: "line", medicine, quantity: 1, available_quantity: 5, unit_price: "100", line_total: "100" }] };
  let state = 0;
  const { default: Cart } = component("../app/cart/page.tsx", {
    react: { useState: initial => state++ === 0 ? [cart, () => {}] : [initial, value => { if (typeof value === "string") messages.push(value); }], useEffect: () => {}, useCallback: fn => fn },
    "@/components/LocaleProvider": locale,
    "@/components/AuthStateProvider": { useAuthenticated: () => true },
    "@/lib/locale": { ...display, formatMoney: value => value, formatNumber: value => String(value), productName: item => item.brand_name },
    "@/lib/storefront": storefront,
    "@/lib/customer-copy": { customerText },
    "@/lib/api": { ApiError, apiFetch: async (path, options) => { requests.push([path, options.method]); throw new ApiError(500, "PRIVATE_DEBUG_SENTINEL"); } },
    "@/lib/checkout-feedback": { checkoutError }
  });
  const buttons = elements(Cart()).filter(node => node.type === "button");
  await buttons.find(node => node.props["aria-label"] === "افزایش تعداد").props.onClick();
  await buttons.find(node => node.props.children === textFor("fa-AF", "remove")).props.onClick();
  assert.deepEqual(requests, [["cart/items/line/", "PATCH"], ["cart/items/line/", "DELETE"]]);
  assert.equal(messages.length, 2);
  for (const message of messages) { assert.match(message, /موقتاً/); assert.doesNotMatch(message, /PRIVATE_DEBUG_SENTINEL/); }
});

test("requested pack survives prescription login and only its approval is sent from history or detail", async () => {
  const item = { id: "approved-rx", status: "APPROVED", can_add_to_cart: true,
    authorized_medicines: ["first", "second"].map(medicine_id => ({ id: medicine_id, medicine_id, max_quantity: 3 })) };
  function render({ detail = false, selected, authenticated = true, expired = false, open = true }) {
    const routes = [], requests = [], effects = [];
    let firstState = true;
    const deps = {
      "@/lib/storefront-policy": { isOrderingOpen: () => open },
      react: {
        useState: initial => {
          const value = firstState ? (detail ? item : [item]) : initial;
          firstState = false;
          return [value, () => {}];
        },
        useEffect: fn => effects.push(fn), useCallback: fn => fn, useRef: initial => ({ current: initial })
      },
      "next/navigation": {
        useRouter: () => ({ replace: url => routes.push(url), push: url => routes.push(url) }),
        useSearchParams: () => new URLSearchParams(selected ? { medicineId: selected } : {})
      },
      "@/lib/auth-navigation": { loginPath }, "@/lib/prescription-selection": prescriptionSelection,
      "@/lib/locale": { formatDateTime: () => "", formatNumber: String },
      "@/lib/status": { prescriptionStatus: String },
      "@/components/AuthStateProvider": { useCustomerSession: () => ({demo:false}), useAuthenticated: () => authenticated },
      "@/components/LocaleProvider": locale, "./LocaleProvider": locale,
      "@/lib/api": { ApiError, apiFetch: async (path, options) => {
        if (expired) throw new ApiError(401, "");
        if (options) requests.push([path, JSON.parse(options.body)]);
        return { added_count: 1 };
      } }
    };
    const tree = detail
      ? component("../components/PrescriptionDetail.tsx", deps).PrescriptionDetail({ id: item.id })
      : component("../app/prescriptions/page.tsx", deps).default();
    return { tree, routes, requests, effects };
  }
  for (const detail of [false, true]) {
    const closed = render({ detail, selected: "first", open: false });
    const nodes = elements(closed.tree);
    assert.equal(nodes.some(node => node.type === "button" && node.props.children === textFor("fa-AF", "add")), false);
    assert.equal(nodes.some(node => node.props?.type === "file"), false);
    assert.ok(nodes.some(node => node.props?.href?.includes("approved-rx/file")), "Existing private records stay accessible");
    for (const selected of ["first", "second", "unapproved", null]) {
      const { tree, routes, requests } = render({ detail, selected });
      const action = elements(tree).find(el => el.type === "button" && el.props.children ===
        textFor("fa-AF", selected ? "add" : "addBundle"));
      if (selected === "unapproved") { assert.equal(action, undefined); continue; }
      assert.ok(action);
      await action.props.onClick();
      await new Promise(resolve => setImmediate(resolve));
      const endpoint = selected ? "add-selected-to-cart" : "add-authorized-to-cart";
      assert.deepEqual(requests, [[`prescriptions/approved-rx/${endpoint}/`, selected ? { medicine_id: selected } : {}]]);
      assert.deepEqual(routes, ["/cart"]);
    }
  }
  for (const options of [{ authenticated: false }, { authenticated: true, expired: true }, { detail: true, expired: true }]) {
    const { effects, routes } = render({ ...options, selected: "second" });
    effects[0]();
    await new Promise(resolve => setImmediate(resolve));
    const expected = options.detail ? "/account/prescriptions/approved-rx" : "/account/prescriptions";
    assert.deepEqual(routes, [loginPath(expected + "?medicineId=second")]);
  }
});

test("account overview leaves loading for a localized request error and retains the login redirect", async () => {
  for (const status of [500, 401]) {
    let position = 0, effect;
    const values = [null, 0, 0, null, ""], routes = [];
    const { default: Account } = component("../app/account/page.tsx", {
      react: { useState: () => { const index = position++; return [values[index], value => { values[index] = value; }]; }, useEffect: fn => { effect = fn; } },
      "@/components/LocaleProvider": locale,
      "next/navigation": { useRouter: () => ({ push: path => routes.push(path) }) },
      "@/lib/api": { ApiError, apiFetch: async () => { throw new ApiError(status, "PRIVATE_DEBUG_SENTINEL"); } },
      "@/lib/account-feedback": { accountError },
      "@/lib/auth-navigation": { loginPath: path => `/login?returnTo=${encodeURIComponent(path)}` }
    });
    Account(); effect();
    await new Promise(resolve => setImmediate(resolve));
    position = 0;
    const tree = Account();
    if (status === 500) {
      const alert = elements(tree).find(node => node.props?.role === "alert");
      assert.match(alert.props.children, /موقتاً/);
      assert.doesNotMatch(alert.props.children, /PRIVATE_DEBUG_SENTINEL/);
      assert.equal(elements(tree).some(node => node.props?.className === "loading"), false);
    } else assert.deepEqual(routes, ["/login?returnTo=%2Faccount"]);
  }
});

test("closed direct cart, checkout and upload routes never mount a write form or call the API", async () => {
  for (const path of ["cart", "checkout", "checkout/login", "prescriptions/upload"]) {
    const effects = [];
    const calls = [];
    const unavailable = () => null;
    const { default: Page } = component(`../app/${path}/page.tsx`, {
      react: {
        useState: initial => [initial, () => {}],
        useEffect: effect => effects.push(effect), useCallback: fn => fn
      },
      "@/lib/storefront-policy": { isOrderingOpen: () => false },
      "@/components/LocaleProvider": locale,
      "@/components/AuthStateProvider": { useAuthenticated: () => true },
      "@/lib/api": { apiFetch: (...args) => calls.push(args) },
      "@/app/cart/OrderingUnavailable": { OrderingUnavailable: unavailable },
      "./OrderingUnavailable": { OrderingUnavailable: unavailable }
    });
    const tree = Page();
    assert.equal(tree.type, unavailable, path);
    assert.equal(Boolean(tree.props.prescription), path === "prescriptions/upload");
    for (const effect of effects) effect();
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(calls, []);
  }
});
