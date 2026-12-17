"use client";

import Link from "next/link";
import { useSearchParams, useRouter, usePathname } from "next/navigation";
import { Fragment, useState, type FormEvent } from "react";
import { apiFetch, backendProxyPath } from "@/lib/api";
import { useLocale } from "@/components/LocaleProvider";
import { useStaffText, useWorklist } from "./worklist";
import { StaffIcon } from "./StaffIcon";
import { useStaffProfile } from "./StaffShell";
import {
  Badges,
  Overlay,
  Photo,
  endpoint,
  labels,
  failure,
  type Choices,
  type Detail,
  type Mode,
  type Open,
  type Product,
} from "./UnifiedCommon";
import { UnifiedForm } from "./UnifiedForm";
import { Batches, ProductInfo, StockForm } from "./UnifiedInventory";
import css from "./Unified.module.css";

type Page = { count: number; results: Product[] };
type Panel = { mode: Mode; id?: string; batch?: string };

export function UnifiedProducts({ inventory = false }: { inventory?: boolean }) {
  const params = useSearchParams();
  return <Desk key={params.toString()} inventory={inventory} />;
}

function Desk({ inventory }: { inventory: boolean }) {
  const { access } = useStaffProfile();
  const t = useStaffText(),
    l = labels(t),
    params = useSearchParams(),
    path = usePathname(),
    router = useRouter();
  const { locale } = useLocale();
  const [revision, reload] = useState(0);
  const [search, find] = useState(params.get("search") || params.get("q") || "");
  const [page, show] = useState(1);
  const [filter, choose] = useState(
    params.get("filter") ||
      ({ QUARANTINED: "quarantine", PENDING: "pending", EXPIRED: "expired" } as Record<string, string>)[
        params.get("status") || ""
      ] ||
      "",
  );
  const [category, group] = useState(params.get("category") || "");
  const [expiry, until] = useState("");
  const [expanded, expand] = useState("");
  const [notice, tell] = useState(""),
    [alert, warn] = useState("");
  const [panel, set] = useState<Panel | undefined>(() =>
    params.has("add") || params.has("new")
      ? { mode: "add" }
      : params.get("product")
        ? { mode: "view", id: params.get("product")! }
        : undefined,
  );
  const [busy, setBusy] = useState(false);
  const [branchId, assign] = useState(params.get("branch") || "");
  const references = useWorklist<Choices>(endpoint + "?choices=1", revision);
  const choices = references.data;
  const clinical = Boolean(choices?.branches.length);
  const branch = branchId || choices?.branch || "";
  const query = new URLSearchParams({ page: String(page), search, category, filter, expiry, branch });
  const list = useWorklist<Page>(choices ? endpoint + "?" + query : "", revision);
  const detail = useWorklist<Detail>(
    choices && panel?.id ? endpoint + panel.id + "/?branch=" + branch : "",
    revision,
  );
  const item = detail.data;
  const all = list.data;
  const open: Open = (mode, id, batch) => {
    warn("");
    tell("");
    set({ mode, id, batch });
  };
  function close() {
    set(undefined);
    if (params.has("add") || params.has("new") || params.has("product")) {
      const next = new URLSearchParams(params.toString());
      for (const key of ["add", "new", "product"]) next.delete(key);
      router.replace(path + (next.size ? "?" + next : ""), { scroll: false });
    }
  }
  function done(id?: string, name?: string) {
    warn("");
    tell(l.saved);
    expand("");
    show(1);
    if (name) {
      find(name);
      choose("");
      group("");
      until("");
    }
    reload((v) => v + 1);
    if (id && name) {
      set(undefined);
      if (params.has("add") || params.has("new") || params.has("product")) {
        const next = new URLSearchParams({ search: name });
        if (branch) next.set("branch", branch);
        router.replace(path + "?" + next, { scroll: false });
      }
    } else close();
  }
  async function lifecycle(row: Product, action: string) {
    if (busy) return;
    if (
      action === "archive" &&
      !window.confirm(
        t(
          "Archive this product and remove it from sale?",
          "محصول بایگانی و از فروش خارج شود؟",
          "توکی له پلور څخه لرې او آرشیف شي؟",
        ),
      )
    )
      return;
    setBusy(true);
    warn("");
    try {
      await apiFetch(endpoint + row.id + "/", {
        method: "POST",
        body: JSON.stringify({ action, signature: row.signature, branch: branch || null }),
      });
      done();
    } catch (e) {
      warn(failure(e, t));
    } finally {
      setBusy(false);
    }
  }
  const admin = choices?.admin;
  const buttons = {
    add: l.new,
    edit: l.edit,
    view: t("Product details", "جزئیات محصول", "د توکي جزییات"),
    stock: l.stock,
    history: l.history,
    excel: l.excel,
    choose: l.stock,
  };
  const filters = clinical
    ? ["available", "out", "low", "pending", "quarantine", "review", "incomplete", "inactive"]
    : ["review", "incomplete", "inactive"];
  const error = t(
    "Unable to load products. Check your access or retry.",
    "دریافت محصولات ممکن نشد. دسترسی را بررسی کنید یا دوباره کوشش کنید.",
    "توکي را نه غلل. لاسرسی وګورئ یا بیا هڅه وکړئ.",
  );
  const url = (target: string, id?: string) => "/staff/" + target + (id ? "?product=" + id : "");
  const summary = t("Medicines & Products", "دواها و محصولات", "درمل او توکي");
  const inv = t("Inventory & Expiry Dates", "موجودی و تاریخ انقضا", "زېرمه او د پای نېټې");
  const tableHeaders = [
    l.items,
    l.manufacturer,
    l.count,
    ...(inventory ? [l.physical] : []),
    ...(clinical ? [l.purchase_cost] : []),
    l.selling_price,
    l.expiry,
    t("Status", "وضعیت", "حالت"),
    l.actions,
  ];
  const activeChoose = panel?.mode === "choose";
  const tabs = inventory
    ? ["", "available", "low", "out", "expiring", "expired", "pending", "quarantine"]
    : ["", "review", "incomplete", "inactive"];
  const nameOf = (r: Product) =>
    locale === "fa-AF" && r.brand_name_dari
      ? r.brand_name_dari
      : locale === "ps-AF" && r.brand_name_pashto
        ? r.brand_name_pashto
        : r.name;
  const title = inventory ? inv : summary;
  const exportURL = backendProxyPath(endpoint + "?" + query + "&export=xlsx");
  if (inventory && choices && !clinical)
    return (
      <section className="ops-page">
        <h1>{inv}</h1>
        <p>
          {t(
            "Your account needs a pharmacy branch assignment to see stock.",
            "برای دیدن موجودی باید شعبه دواخانه به شما اختصاص داده شود.",
            "د زېرمې لپاره باید څانګه وټاکل شي.",
          )}
        </p>
        <Link className="ops-link" href="/staff/medicines">
          {summary}
        </Link>
      </section>
    );
  return (
    <section className={"ops-page " + css.desk}>
      <div className="ops-heading">
        <div>
          <h1>{title}</h1>
          {inventory && choices && (
            <small>
              {t("Expiry warning", "هشدار انقضا", "د پای خبرتیا")} · {choices.days}{" "}
              {t("days", "روز", "ورځې")} · {l.low} ≤ {choices.low}
            </small>
          )}
        </div>
        <div className={css.actions}>
          {inventory ? (
            <>
              <Link href="/staff/purchase" className="ops-btn primary">
                <StaffIcon name="plus" />
                {l.purchase}
              </Link>
              <button className="ops-btn" onClick={() => open("choose")}>
                {l.stock}
              </button>
            </>
          ) : (
            <>
              <button className="ops-btn primary" onClick={() => open("add")}>
                <StaffIcon name="plus" />
                {l.new}
              </button>
              <button className="ops-btn" onClick={() => open("excel")}>
                {l.excel}
              </button>
            </>
          )}
          <a
            className="ops-btn"
            href={exportURL}
            download={inventory ? "Inventory.xlsx" : "Products.xlsx"}
          >
            {t("Export Excel", "خروجی اکسل", "اکسل ایستل")}
          </a>
        </div>
      </div>
      <div className={css.toolbar}>
        {inventory ? (
          <>
            <Link href="/staff/sales?kind=PURCHASE">{t("Purchases", "خریدها", "پېرونه")}</Link>
            <Link href="/staff/purchase-orders">
              {t("Purchase orders", "سفارش‌های خرید", "د پېر غوښتنې")}
            </Link>
            <Link href="/staff/clinical-safety">
              {t("Recalls & safety", "جمع‌آوری و ایمنی", "خوندیتوب")}
            </Link>
            {admin && (
              <>
                <Link href="/staff/settings">
                  {t("Warning thresholds", "تنظیم هشدارها", "د خبرتیاوو تنظیم")}
                </Link>
                <Link href="/staff/warehouses">{t("Storage", "ذخیره‌گاه", "زېرمتون")}</Link>
                <Link href="/staff/suppliers">{t("Suppliers", "تأمین‌کنندگان", "عرضه کوونکي")}</Link>
              </>
            )}
          </>
        ) : (
          <>
            {admin && (
              <Link href="/staff/categories">
                <StaffIcon name="categories" size={16} />
                {t("Categories", "دسته‌بندی‌ها", "ډلې")}
              </Link>
            )}
            {access.finance && (
              <Link href="/staff/promotions">{t("Promotions", "تخفیف‌ها", "تخفیفونه")}</Link>
            )}
            {clinical && (
              <Link href="/staff/inventory">
                <StaffIcon name="inventory" size={16} />
                {inv}
              </Link>
            )}
          </>
        )}
      </div>
      {notice && (
        <div role="status" className={css.notice}>
          {notice}
        </div>
      )}
      {alert && <p role="alert">{alert}</p>}
      {references.failed || list.failed ? (
        <div role="alert">
          {error}{" "}
          <button className="ops-btn" onClick={() => reload((v) => v + 1)}>
            {l.retry}
          </button>
        </div>
      ) : (
        <div className={css.box}>
          <div className={css.filters}>
            <label className={css.search}>
              <StaffIcon name="search" />
              <input
                type="search"
                value={search}
                placeholder={t(
                  "Name, barcode or manufacturer",
                  "نام، بارکد یا تولیدکننده",
                  "نوم، بارکوډ یا جوړوونکی",
                )}
                aria-label={t("Search products", "جستجوی محصولات", "توکي ولټوئ")}
                onChange={(e) => {
                  find(e.target.value);
                  show(1);
                }}
              />
            </label>
            <select
              aria-label={l.category}
              value={category}
              onChange={(e) => {
                group(e.target.value);
                show(1);
              }}
            >
              <option value="">{t("All categories", "همه دسته‌ها", "ټولې ډلې")}</option>
              {choices?.category.map((label) => (
                <option key={label}>{label}</option>
              ))}
            </select>
            {choices && choices.branches.length > 1 && (
              <select
                value={branch}
                aria-label={l.branch}
                onChange={(e) => {
                  assign(e.target.value);
                  show(1);
                }}
              >
                {choices.branches.map((b) => (
                  <option key={b.id} value={b.id}>
                    {b.name}
                  </option>
                ))}
              </select>
            )}
            {!inventory && clinical && (
              <>
                <select
                  value={filter}
                  aria-label={l.available}
                  onChange={(e) => {
                    choose(e.target.value);
                    show(1);
                  }}
                >
                  <option value="">{t("All statuses", "همه وضعیت‌ها", "ټول حالتونه")}</option>
                  {[...new Set([...filters, "expired", "expiring"])].map((k) => (
                    <option key={k} value={k}>
                      {l[k]}
                    </option>
                  ))}
                </select>
                <select
                  value={expiry}
                  aria-label={l.expiry}
                  onChange={(e) => {
                    until(e.target.value);
                    show(1);
                  }}
                >
                  <option value="">{l.expiry}</option>
                  {["expiring", "expired"].map((k) => (
                    <option key={k} value={k}>
                      {l[k]}
                    </option>
                  ))}
                </select>
              </>
            )}
          </div>
          <div className={css.tabs}>
            {tabs.map((k) => (
              <button
                key={k}
                aria-pressed={filter === k}
                type="button"
                onClick={() => {
                  choose(k);
                  show(1);
                }}
              >
                {k ? l[k] : t("All products", "همه محصولات", "ټول توکي")}
              </button>
            ))}
            <strong>{all?.count ?? "…"}</strong>
          </div>
          {!all ? (
            <p className={css.empty} role="status">
              {l.loading}
            </p>
          ) : !all.results.length ? (
            <p className={css.empty}>
              {t("No matching products", "محصول مشابه یافت نشد", "توکی ونه موندل شو")}
            </p>
          ) : (
            <div className={css.wrap}>
              <table className={css.table}>
                <thead>
                  <tr>
                    {tableHeaders.map((h) => (
                      <th key={h}>{h}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {all.results.map((r) => {
                    const archived = r.flags.includes("inactive"),
                      shown = expanded === r.id;
                    return (
                      <Fragment key={r.id}>
                        <tr>
                          <td>
                            <button
                              className={css.product}
                              onClick={() =>
                                inventory ? expand(shown ? "" : r.id) : open("view", r.id)
                              }
                              aria-expanded={inventory ? shown : undefined}
                            >
                              {inventory && <span>{shown ? "−" : "+"}</span>}
                              <Photo refId={r.photos[0]} />
                              <span>
                                <strong>
                                  <bdi>{nameOf(r)}</bdi>
                                </strong>
                                <small>
                                  {[r.strength, r.pack_size, r.category]
                                    .filter(Boolean)
                                    .map((value, i) => (
                                      <bdi key={i}>
                                        {i > 0 ? " · " : ""}
                                        {value}
                                      </bdi>
                                    ))}
                                </small>
                              </span>
                            </button>
                          </td>
                          <td>
                            <bdi>{r.manufacturer || "—"}</bdi>
                          </td>
                          <td>
                            <strong>{r.available ?? "—"}</strong> <small>{r.selling_unit}</small>
                          </td>
                          {inventory && <td>{r.physical ?? "—"}</td>}
                          {clinical && (
                            <td>
                              <bdi>{r.purchase_price ?? "—"}</bdi>
                            </td>
                          )}
                          <td>
                            <bdi>{r.selling_price ?? "—"}</bdi>
                          </td>
                          <td>
                            <bdi>{r.expiry || "—"}</bdi>
                          </td>
                          <td>
                            <Badges item={r} />
                          </td>
                          <td>
                            <div className={css.rowTools}>
                              {!archived && (
                                <button
                                  className={css.inlineBtn}
                                  onClick={() =>
                                    inventory && r.linked ? open("history", r.id) : open("edit", r.id)
                                  }
                                >
                                  {inventory && r.linked ? l.history : l.edit}
                                </button>
                              )}
                              <label className={css.overflow}>
                                <span aria-hidden="true">•••</span>
                                <select
                                  aria-label={l.actions + " · " + r.name}
                                  disabled={busy}
                                  value=""
                                  onChange={(e) => {
                                    const target = e.target.value;
                                    if (["archive", "restore"].includes(target))
                                      void lifecycle(r, target);
                                    else if (["purchase", "sale"].includes(target))
                                      router.push(url(target, r.id));
                                    else if (target) open(target as Mode, r.id);
                                  }}
                                >
                                  <option value="" disabled>
                                    {l.actions}
                                  </option>
                                  <option value="view">{l.view}</option>
                                  {!archived && <option value="edit">{l.edit}</option>}
                                  {clinical && r.linked && (
                                    <>
                                      {!archived && <option value="purchase">{l.purchase}</option>}
                                      {!archived && access.counter_open && (
                                        <option value="sale" disabled={!r.available}>
                                          {l.sale}
                                        </option>
                                      )}
                                      <option value="history">{l.history}</option>
                                      {!!r.batches.length && <option value="stock">{l.stock}</option>}
                                    </>
                                  )}
                                  {(clinical || !r.linked) && (
                                    <option value={archived ? "restore" : "archive"}>
                                      {archived ? l.restore : l.archive}
                                    </option>
                                  )}
                                </select>
                              </label>
                            </div>
                          </td>
                        </tr>
                        {shown && (
                          <tr>
                            <td colSpan={tableHeaders.length}>
                              <Batches item={r} open={open} />
                            </td>
                          </tr>
                        )}
                      </Fragment>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
          {all && all.count > 25 && (
            <div className={css.pager}>
              <button className="ops-btn" disabled={page === 1} onClick={() => show(page - 1)}>
                {t("Previous", "قبلی", "مخکینی")}
              </button>
              <bdi>
                {page} / {Math.ceil(all.count / 25)}
              </bdi>
              <button
                className="ops-btn"
                disabled={page * 25 >= all.count}
                onClick={() => show(page + 1)}
              >
                {t("Next", "بعدی", "بل")}
              </button>
            </div>
          )}
        </div>
      )}
      {panel && (
        <Overlay
          title={buttons[panel.mode]}
          close={close}
          busy={busy}
          key={panel.mode + (panel.id || "")}
        >
          {clinical && item?.stale && (panel.mode === "edit" || panel.mode === "view") && (
            <div className={css.note}>
              <p>
                {t(
                  "The listed pack changed after these edits were proposed. Recheck both versions before publishing.",
                  "بستۀ موجود پس از این پیشنهاد تغییر کرده است. پیش از نشر هر دو نسخه را بررسی کنید.",
                  "په لړلیک کې بسته تر وړاندیز وروسته بدله شوې. تر خپرولو مخکې دواړه نسخې وګورئ.",
                )}
              </p>
              <button
                className="ops-btn"
                disabled={busy}
                onClick={() => {
                  if (
                    window.confirm(
                      t(
                        "Replace the proposed details and photos with the current listing? The decision history is kept.",
                        "معلومات و تصاویر پیشنهادی با نسخۀ موجود جایگزین شود؟ سابقه حفظ می‌شود.",
                        "وړاندیز شوي معلومات او انځورونه په اوسني لړلیک بدل شي؟ تاریخچه ساتل کېږي.",
                      ),
                    )
                  )
                    void lifecycle(item, "refresh");
                }}
              >
                {t("Use current listing", "استفاده از نسخۀ موجود", "اوسنی لړلیک وکاروئ")}
              </button>
            </div>
          )}
          {detail.failed || references.failed ? (
            <p role="alert" className={css.empty}>
              {error}
            </p>
          ) : !choices || (panel.id && !item) ? (
            <p className={css.empty}>{l.loading}</p>
          ) : activeChoose ? (
            <ChooseStock branch={branch} open={open} />
          ) : panel.mode === "excel" ? (
            <Excel done={done} busy={busy} setBusy={setBusy} admin={choices.admin} />
          ) : panel.mode === "add" || panel.mode === "edit" ? (
            <UnifiedForm {...{ item, choices, branch, done, close, busy, setBusy }} />
          ) : panel.mode === "stock" && item ? (
            <StockForm item={item} batch={panel.batch} {...{ branch, done, busy, setBusy }} />
          ) : item ? (
            <ProductInfo item={item} open={open} history={panel.mode === "history"} />
          ) : null}
        </Overlay>
      )}
    </section>
  );
}

function ChooseStock({ branch, open }: { branch: string; open: Open }) {
  const t = useStaffText(),
    l = labels(t);
  const [query, find] = useState("");
  const result = useWorklist<Page>(
    endpoint + "?" + new URLSearchParams({ branch, search: query, limit: "100" }),
    0,
  );
  const matches = result.data?.results.filter((r) => r.batches.some((b) => !b.historical));
  return (
    <div className={css.inner}>
      <label>
        {l.name}
        <input type="search" value={query} onChange={(e) => find(e.target.value)} />
      </label>
      {matches?.map((r) => (
        <button key={r.id} className={css.product} onClick={() => open("stock", r.id)}>
          <Photo refId={r.photos[0]} />
          <bdi>
            {r.name} · {r.strength}
          </bdi>
          <strong>
            {r.physical} {r.selling_unit}
          </strong>
        </button>
      ))}
      {!matches?.length && (
        <p>
          {matches
            ? t(
                "No editable batch found. Search for another product or record a purchase.",
                "بچ قابل تغییر نیست. محصول دیگر را جستجو یا خرید را ثبت کنید.",
                "بله بسته ولټوئ یا پېر ثبت کړئ.",
              )
            : l.loading}
        </p>
      )}
    </div>
  );
}

function Excel({
  done,
  busy,
  setBusy,
  admin,
}: {
  done: () => void;
  busy: boolean;
  setBusy: (v: boolean) => void;
  admin: boolean;
}) {
  const t = useStaffText(),
    l = labels(t);
  const [preview, set] = useState<{ digest: string; count: number }>();
  const [error, fail] = useState("");
  async function load(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    fail("");
    const body = new FormData(e.currentTarget);
    body.set("action", "excel");
    if (preview) body.set("digest", preview.digest);
    try {
      const r = await apiFetch<{ digest: string; count: number; applied: boolean }>(endpoint, {
        method: "POST",
        body,
      });
      if (r.applied) done();
      else set(r);
    } catch (e) {
      fail(failure(e, t));
    } finally {
      setBusy(false);
    }
  }
  return (
    <form className={css.form} onSubmit={load}>
      <div className={css.inner}>
        <a
          className="ops-link"
          href={backendProxyPath(endpoint + "?export=xlsx")}
          download="Products.xlsx"
        >
          {t("Download product workbook", "دریافت فایل محصولات", "د توکو فایل راواخلئ")}
        </a>
        <p>
          {t(
            "Edit Products. Leave the first two columns blank for new rows. Import changes product details only. Stock and dispensing permissions stay unchanged.",
            "جدول Products را ویرایش کنید. دو ستون اول ردیف جدید را خالی بگذارید. فقط معلومات محصول تغییر می‌کند. موجودی و اجازه عرضه تغییر نمی‌کند.",
            "د Products جدول سم کړئ. د نوي توکي لومړي دوه ستونونه تش پرېږدئ. یوازې د توکي معلومات بدلېږي.",
          )}
        </p>
        <input
          type="file"
          name="file"
          aria-label={l.excel}
          accept=".xlsx"
          onChange={() => set(undefined)}
          required
        />
        {preview && (
          <p>
            {t("Products to update", "محصولات برای تغییر", "د بدلون توکي")} · {preview.count}
          </p>
        )}
        {admin && (
          <details>
            <summary>{t("Supplier files", "فایل‌های تأمین‌کننده", "د عرضه کوونکي فایلونه")}</summary>
            <Link className="ops-link" href="/staff/medicines/import">
              {t(
                "Supplier import tools",
                "ابزار ورود اطلاعات تأمین‌کننده",
                "د عرضه کوونکي معلومات راوړل",
              )}
            </Link>
          </details>
        )}
      </div>
      <footer className={css.footer}>
        {error && <span role="alert">{error}</span>}
        <button className="ops-btn primary" disabled={busy || preview?.count === 0}>
          {preview ? l.excel : t("Preview", "پیش‌نمایش", "مخکتنه")}
        </button>
      </footer>
    </form>
  );
}
