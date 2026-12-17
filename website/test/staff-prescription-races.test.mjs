import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import test from "node:test";
import ts from "typescript";
import * as prescriptions from "../lib/staff-prescriptions.ts";
import * as copy from "../lib/staff-copy.ts";

// Exercise the actual component's handlers with controllable promises and hook state.
const require = createRequire(import.meta.url);
const source = readFileSync(new URL("../components/staff/StaffPrescriptionManager.tsx", import.meta.url), "utf8");
const code = ts.transpileModule(source, {
  compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 }
}).outputText;
const flush = () => new Promise(resolve => setImmediate(resolve));
const profile = { role: "PHARMACIST", email: "reviewer@example.test", can_review_prescriptions: true };
const records = ["first", "second"].map(id => ({
  id, patient_name: id, status: "UNDER_REVIEW", reviewer_email: profile.email,
  content_type: "application/pdf", history: [], authorized_medicines: []
}));
const packs = ["A", "B"].map(id => ({id, sku: "PACK-" + id, brand_name: id}));
const snapshot = (pack, marker) => ({
  medicine_id: pack.id, sku: pack.sku, dispensing_status: "prescription", review_token: marker
});
function nodes(tree) {
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  if (!tree?.props) return [];
  return [tree, ...nodes(tree.props.children)];
}

async function fixture() {
  const requests = [], posts = [], hooks = [];
  let cursor, effects, tree;
  const api = {
    ApiError: class extends Error {},
    async apiFetch(path, options) {
      if (path === "auth/me/") return profile;
      if (path.startsWith("staff/prescriptions/?")) return { results: records, count: records.length };
      if (options?.method === "POST") {
        posts.push({path, ...JSON.parse(options.body)});
        return records.find(record => path.includes("/" + record.id + "/"));
      }
      const response = Promise.withResolvers();
      requests.push({path, ...response});
      return response.promise;
    }
  };
  const react = {
    useCallback: fn => fn,
    useMemo: fn => fn(),
    useRef: current => hooks[cursor++] ??= { current },
    useEffect: fn => effects.push(fn),
    useState(initial) {
      const index = cursor++;
      if (!(index in hooks)) hooks[index] = initial;
      return [hooks[index], value => {
        hooks[index] = typeof value === "function" ? value(hooks[index]) : value;
      }];
    }
  };
  const modules = {
    react, "@/lib/api":api, "@/lib/staff-prescriptions":prescriptions, "@/lib/staff-copy":copy,
    "@/components/LocaleProvider": { useLocale: () => ({locale:"en"}) }
  };
  const exports = {};
  new Function("require","exports",code)(name => modules[name] ?? require(name), exports);
  function render() {
    cursor = 0;
    effects = [];
    tree = nodes(exports.StaffPrescriptionManager());
  }
  function byClass(value) { return tree.filter(n => n.props.className === value); }
  function request(prefix) {
    const item = requests.shift();
    assert.ok(item?.path.startsWith(prefix), "Expected request for " + prefix);
    return item;
  }
  function open(index) {
    byClass("staff-table-action")[index].props.onClick();
    return request("staff/prescriptions/" + records[index].id + "/");
  }
  async function finish(item, result) {
    item.resolve(result);
    await flush();
    render();
  }
  function approve() {
    tree.find(n => n.type === "button" && n.props.children === "Approve prescription").props.onClick();
    render();
  }
  function close(actionOnly = false) {
    const modal = tree.find(n => n.props.role === (actionOnly ? "alertdialog" : "dialog"));
    nodes(modal).find(n => n.type === "button").props.onClick();
    render();
  }
  function search() {
    nodes(byClass("staff-medicine-picker staff-form-wide")[0]).find(n => n.type === "button").props.onClick();
    render();
    return request("medicines/?");
  }
  function add(index) {
    nodes(byClass("staff-prescription-medicine-results")[0]).filter(n => n.type === "button")[index].props.onClick();
    render();
    return request("staff/medicines/" + packs[index].id + "/dispensing-review/");
  }
  render();
  effects[0]();
  await flush();
  render();
  return {
    open, finish, approve, close, search, add, byClass, posts, render,
    submit: () => byClass("staff-cms-form")[0].props.onSubmit({preventDefault(){}}),
    disabled: () => nodes(byClass("staff-modal-actions staff-form-wide")[0]).at(-1).props.disabled,
    title: () => tree.find(n => n.props.id === "prescription-detail-title").props.children.join(""),
    errors: () => tree.filter(n => n.props.role === "alert")
  };
}

test("an old pack response cannot enter another patient's approval or unblock its identical lookup", async () => {
  const ui = await fixture();
  await ui.finish(ui.open(0), records[0]);
  ui.approve();
  await ui.finish(ui.search(), {results:packs});
  const late = ui.add(0);
  ui.close(true);
  ui.close();
  await ui.finish(ui.open(1), records[1]);
  ui.approve();
  await ui.finish(ui.search(), {results:packs});
  const current = ui.add(0);
  await ui.finish(ui.add(1), snapshot(packs[1],"current-B"));
  await ui.finish(late, snapshot(packs[0],"stale-A"));
  assert.equal(ui.byClass("staff-authorization-row").length, 1);
  assert.equal(ui.disabled(), true);
  await ui.submit();
  assert.equal(ui.posts.length, 0);
  await ui.finish(current, snapshot(packs[0],"current-A"));
  assert.equal(ui.disabled(), false);
  await ui.submit();
  assert.equal(ui.posts.length, 1);
  assert.equal(ui.posts[0].path, "staff/prescriptions/second/approve/");
  assert.deepEqual(ui.posts[0].authorized_items.map(i => i.review_token), ["current-B","current-A"]);
});

test("a new decision on the same prescription rejects late successes and failures", async () => {
  const ui = await fixture();
  await ui.finish(ui.open(0), records[0]);
  ui.approve();
  await ui.finish(ui.search(), {results:packs});
  const late = ui.add(0), failed = ui.add(1);
  ui.close(true);
  ui.approve();
  failed.reject(new Error("old failure"));
  await ui.finish(late, snapshot(packs[0],"old"));
  assert.equal(ui.byClass("staff-authorization-row").length, 0);
  assert.equal(ui.errors().length, 0);
  assert.equal(ui.disabled(), true);
});

test("late detail and search responses cannot replace a newer selection", async () => {
  const ui = await fixture();
  const late = ui.open(0), chosen = ui.open(1);
  await ui.finish(chosen, records[1]);
  await ui.finish(late, records[0]);
  assert.match(ui.title(), /second/);
  ui.approve();
  const oldSearch = ui.search();
  ui.close(true);
  ui.approve();
  const newSearch = ui.search();
  await ui.finish(oldSearch, {results:packs});
  assert.equal(ui.byClass("staff-prescription-medicine-results").length, 0);
  await ui.finish(newSearch, {results:packs});
  await ui.finish(ui.add(0), snapshot(packs[1],"mismatched"));
  assert.equal(ui.byClass("staff-authorization-row").length, 0);
  assert.equal(ui.errors().length, 1);
});
