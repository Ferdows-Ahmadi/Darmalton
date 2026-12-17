"use client";
import Link from "next/link";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { apiFetch } from "@/lib/api";
import { StaffIcon } from "./StaffIcon";
import { useStaffText, useWorklist } from "./worklist";
import {
  afn,
  BranchPicker,
  cents,
  formatted,
  KindName,
  MissingBranch,
  payment,
  problem,
  root,
  usePosting,
  type Config,
  type Branch,
  type T,
} from "./CounterShared";
import { CounterReceipt } from "./CounterHistory";
import "./counter.css";

type Mode = "PURCHASE" | "SALE";
type Pack = {
  id: string;
  name: string;
  fa: string;
  ps: string;
  maker: string;
  rx: boolean;
  strength: string;
  pack: string;
  unit: string;
  barcode: string | null;
  kind: "medicine" | "other";
  price: string | null;
  available: number;
  reason: string;
  offer: { id: string; price: string; name: string } | null;
};
type Line = {
  row: string;
  pack: Pack;
  quantity: string;
  cost: string;
  batch: string;
  expiry: string;
  permanent: boolean;
  discount: boolean;
};
type Customer = { id: string; name: string; phone: string | null };
type Rx = { id: string; expires: string; covers: { product: string; name: string; quantity: number }[] };
type Basket = { lines: Line[]; customer: Customer | null; rx: string };
const empty: Basket = { lines: [], customer: null, rx: "" };
const make = (p: Pack): Line => ({
  row: crypto.randomUUID(),
  pack: p,
  quantity: "1",
  cost: "",
  batch: "",
  expiry: "",
  permanent: false,
  discount: false,
});
const linePrice = (l: Line) => (l.discount && l.pack.offer ? l.pack.offer.price : l.pack.price);
const label = (p: Pack, t: T) =>
  t(
    p.name,
    p.fa ? [p.fa, p.strength].filter(Boolean).join(" ") : p.name,
    p.ps ? [p.ps, p.strength].filter(Boolean).join(" ") : p.name,
  );
const subtitle = (p: Pack) => [p.maker, p.pack, p.unit].filter(Boolean).join(" · ");
const block = (p: Pack, t: T) =>
  p.reason === "review"
    ? t("Needs review", "نیاز به تأیید", "کتنې ته اړتیا لري")
    : p.reason === "price"
      ? t("No price", "بدون قیمت", "بې بیې")
      : t("Out of stock", "ناموجود", "نشته");
const receiptHref = (mode: Mode, branch: string) => "/staff/sales?kind=" + mode + "&branch=" + branch;
type Workspace = { mode: Mode; product?: string; branch?: string };

export function CounterDesk({ mode, branch, product }: Workspace) {
  const t = useStaffText();
  const { data, failed } = useWorklist<Config>(root + "context/", 0);
  const [selection, choose] = useState("");
  const [locked, lock] = useState(false);
  const [reset, setReset] = useState(0);
  const options = data?.branches.filter((b) => b.clinical) || [];
  const active =
    options.find((b) => b.id === (selection || branch)) ||
    options.find((b) => b.preferred) ||
    options[0];
  return (
    <div className="ops-page counter">
      <div className="ops-heading">
        <h1>
          <KindName kind={mode} />
        </h1>
        {active && (
          <div className="ct-tools">
            <BranchPicker branches={options} id={active.id} change={choose} disabled={locked} />
            <Link href={receiptHref(mode, active.id)} className="ct-link">
              <StaffIcon name="orders" size={17} />
              {mode === "SALE"
                ? t("Sales history", "سابقهٔ فروش", "د پلور مخینه")
                : t("Purchase history", "سابقهٔ خرید", "د پېرود مخینه")}
            </Link>
          </div>
        )}
      </div>
      {failed || (data && !active) ? (
        <MissingBranch failed={failed} />
      ) : !data ? (
        <p>{t("Loading…", "در حال بارگذاری…", "را اخلي…")}</p>
      ) : (
        <Loaded
          key={active.id + reset + (product || "")}
          branch={active}
          product={reset ? undefined : product}
          mode={mode}
          config={data}
          lock={lock}
          reset={() => {
            setReset((v) => v + 1);
            lock(false);
          }}
        />
      )}
    </div>
  );
}

function Loaded({
  mode,
  product,
  branch,
  config,
  lock,
  reset,
}: {
  mode: Mode;
  branch: Branch;
  product?: string;
  config: Config;
  lock: (v: boolean) => void;
  reset: () => void;
}) {
  const t = useStaffText();
  const { data, failed } = useWorklist<{ results: Pack[] }>(
    product ? root + "products/?branch=" + branch.id + "&product=" + encodeURIComponent(product) : "",
    0,
  );
  if (product && !failed && !data) return <p>{t("Loading…", "در حال بارگذاری…", "را اخلي…")}</p>;
  const chosen = data?.results[0];
  const unavailable = !!product && (!chosen || (mode === "SALE" && !!chosen.reason));
  return (
    <>
      {unavailable && (
        <p role="alert">
          {chosen
            ? block(chosen, t)
            : t(
                "Set a selling unit on the product before recording stock.",
                "ابتدا واحد فروش محصول را تعیین کنید.",
                "لومړی د محصول د پلور واحد وټاکئ.",
              )}{" "}
          <Link href="/staff/medicines">{t("Products", "محصولات", "محصولات")}</Link>
        </p>
      )}
      <Editor
        mode={mode}
        branch={branch}
        config={config}
        reset={reset}
        lock={lock}
        initial={unavailable ? undefined : chosen}
      />
    </>
  );
}

function ProductPicker({
  purchase,
  branch,
  add,
}: {
  purchase: boolean;
  branch: string;
  add: (p: Pack) => void;
}) {
  const t = useStaffText(),
    search = useRef<HTMLInputElement>(null);
  const [q, set] = useState("");
  const [term, commit] = useState("");
  const [refresh, reload] = useState(0);
  useEffect(() => {
    const timer = setTimeout(() => commit(q.trim()), 185);
    return () => clearTimeout(timer);
  }, [q]);
  const { data, failed } = useWorklist<{ results: Pack[] }>(
    root + "products/?branch=" + branch + "&search=" + encodeURIComponent(term),
    refresh,
  );
  function choose(p: Pack) {
    if (!purchase && p.reason) return;
    add(p);
    set("");
    commit("");
    search.current?.focus();
  }
  return (
    <section className="ops-box ct-picker">
      <div className="ct-row">
        <h2>{t("Medicines & products", "دواها و محصولات", "درمل او محصولات")}</h2>
        <button
          className="ct-icon"
          type="button"
          aria-label={t("Refresh", "تازه‌سازی", "تازه کول")}
          onClick={() => reload((n) => n + 1)}
        >
          <StaffIcon name="refresh" size={16} />
        </button>
      </div>
      <form
        className="ct-search"
        onSubmit={(e) => {
          e.preventDefault();
          if (!q.trim() || term !== q.trim()) return;
          const p =
            data?.results.find((p) => p.barcode === term) ||
            (data?.results.length === 1 ? data.results[0] : null);
          if (p) choose(p);
        }}
      >
        <StaffIcon name="search" size={18} />
        <input
          ref={search}
          type="search"
          autoComplete="off"
          maxLength={180}
          value={q}
          onChange={(e) => set(e.target.value)}
          aria-label={t("Search by name or barcode", "جستجو با نام یا بارکد", "په نوم یا بارکوډ لټون")}
          placeholder={t("Search by name or barcode", "جستجو با نام یا بارکد", "په نوم یا بارکوډ لټون")}
        />
      </form>
      <div className="ct-packs">
        {failed ? (
          <MissingBranch failed />
        ) : !data || term !== q.trim() ? (
          <p>{t("Searching…", "در حال جستجو…", "لټوي…")}</p>
        ) : data.results.length === 0 ? (
          <p>
            {t(
              "No matching products with a selling unit.",
              "محصول با واحد فروش یافت نشد.",
              "د پلور واحد لرونکی محصول ونه موندل شو.",
            )}{" "}
            <Link href="/staff/medicines">{t("Products", "محصولات", "محصولات")}</Link>
          </p>
        ) : (
          data.results.map((p) => (
            <button
              key={p.id}
              type="button"
              className="ct-pack"
              disabled={!purchase && !!p.reason}
              onClick={() => choose(p)}
            >
              <span>
                <strong>
                  <bdi>{label(p, t)}</bdi>
                </strong>
                <small>
                  <bdi>{subtitle(p)}</bdi>
                </small>
              </span>
              <span className="ct-right">
                {p.price && <bdi>{formatted(p.price)}</bdi>}
                <small>
                  {p.reason ? (
                    block(p, t)
                  ) : (
                    <>
                      {p.available} {t("available", "موجود", "شته")}
                    </>
                  )}
                </small>
              </span>
              {(purchase || !p.reason) && <StaffIcon name="plus" size={17} />}
            </button>
          ))
        )}
      </div>
    </section>
  );
}

function LineEditor({
  line,
  purchase,
  today,
  patch,
  remove,
}: {
  line: Line;
  purchase: boolean;
  today: string;
  patch: (p: Partial<Line>) => void;
  remove: () => void;
}) {
  const t = useStaffText();
  const p = line.pack;
  const count = Number(line.quantity);
  const held = p.kind === "medicine" && (!line.batch || !line.expiry);
  const expired = !!line.expiry && line.expiry <= today;
  return (
    <div className="ct-line">
      <div className="ct-row">
        <div>
          <strong>
            <bdi>{label(p, t)}</bdi>
          </strong>{" "}
          {p.rx && <span className="ct-badge">{t("Prescription", "نسخه", "نسخه")}</span>}
          <small>
            <bdi>{subtitle(p)}</bdi>
          </small>
        </div>
        <button
          className="ct-icon"
          aria-label={t("Remove", "حذف", "لرې کول") + " " + p.name}
          type="button"
          onClick={remove}
        >
          <StaffIcon name="close" size={17} />
        </button>
      </div>
      <div className="ct-fields">
        <label>
          {t("Quantity", "تعداد", "شمېر")}
          <input
            type="number"
            dir="ltr"
            step="1"
            min="1"
            max={purchase ? 1000000 : p.available}
            required
            value={line.quantity}
            onChange={(e) => patch({ quantity: e.target.value })}
          />
        </label>
        <label>
          {purchase
            ? t("Purchase unit", "واحد خرید", "د پېرود واحد")
            : t("Selling unit", "واحد فروش", "د پلور واحد")}
          <select value={p.unit} onChange={() => {}}>
            <option value={p.unit}>{p.unit}</option>
          </select>
        </label>
        {purchase ? (
          <label>
            {t("Unit cost (AFN)", "قیمت خرید فی واحد (؋)", "د واحد بیه (؋)")}
            <input
              type="number"
              step="0.01"
              min="0.01"
              max="999999999999.99"
              placeholder="0.00"
              required
              dir="ltr"
              value={line.cost}
              onChange={(e) => patch({ cost: e.target.value })}
            />
          </label>
        ) : (
          <div className="ct-read">
            <small>{t("Unit price", "قیمت فی واحد", "د واحد بیه")}</small>
            <bdi>{formatted(linePrice(line) || "0")}</bdi>
          </div>
        )}
        <div className="ct-read">
          <small>{t("Total", "مجموع", "ټول")}</small>
          <strong>
            <bdi>{afn(count * cents(purchase ? line.cost : linePrice(line)))}</bdi>
          </strong>
        </div>
      </div>
      {purchase ? (
        <>
          <div className="ct-fields two">
            <label>
              {t("Batch number", "شمارهٔ بچ", "د جوپې شمېره")}
              <input
                value={line.batch}
                maxLength={100}
                onChange={(e) => patch({ batch: e.target.value })}
              />
            </label>
            <label>
              {t("Expiry date", "تاریخ انقضا", "د پای نېټه")}
              <input
                type="date"
                value={line.expiry}
                disabled={line.permanent}
                onChange={(e) => patch({ expiry: e.target.value })}
              />
            </label>
          </div>
          {p.kind === "other" && (
            <label className="inline">
              <input
                type="checkbox"
                checked={line.permanent}
                onChange={(e) => patch({ permanent: e.target.checked, expiry: "" })}
              />
              {t(
                "This item has no expiry date",
                "این محصول تاریخ انقضا ندارد",
                "دا توکی د پای نېټه نه لري",
              )}
            </label>
          )}
          {expired ? (
            <p className="ct-warning">
              {t(
                "Expired stock will be held separately.",
                "موجودی منقضی جدا نگهداری می‌شود.",
                "پای ته رسېدلي توکي جلا ساتل کېږي.",
              )}
            </p>
          ) : (
            (held || (!line.expiry && !line.permanent) || p.reason === "review" || !p.price) && (
              <p className="ct-warning">
                {t(
                  "Received stock stays off sale until the pack, price, batch and expiry are verified.",
                  "محصول ثبت می‌شود. فروش پس از تأیید بسته، قیمت، بچ و انقضا ممکن است.",
                  "توکي ثبتېږي. پلور د بستې، بیې، جوپې او پای له تایید وروسته کېږي.",
                )}
              </p>
            )
          )}
        </>
      ) : (
        p.offer && (
          <label className="inline">
            <input
              type="checkbox"
              checked={line.discount}
              onChange={(e) => patch({ discount: e.target.checked })}
            />
            {t("Apply discount", "تطبیق تخفیف", "تخفیف پلي کول")} · {p.offer.name}{" "}
            <bdi>{formatted(p.offer.price)}</bdi>
          </label>
        )
      )}
    </div>
  );
}

function CustomerField({
  branch,
  basket,
  set,
}: {
  branch: string;
  basket: Basket;
  set: (patch: Partial<Basket>) => void;
}) {
  const t = useStaffText();
  const { customer: person, lines } = basket;
  const needed = lines.filter((l) => l.pack.rx);
  const [term, query] = useState(""),
    [list, results] = useState<Customer[]>();
  const [error, message] = useState("");
  const [rx, choices] = useState<Rx[]>();
  const [busy, waiting] = useState(false);
  const [expand, toggle] = useState(false);
  const required = needed.length > 0;
  const visible = required || expand || !!person;
  async function find() {
    waiting(true);
    message("");
    results(undefined);
    try {
      const data = await apiFetch<{ customers: Customer[] }>(root + "customers/", {
        method: "POST",
        body: JSON.stringify({ branch, search: term.trim() }),
      });
      results(data.customers);
    } catch (e) {
      message(problem(e, t));
    } finally {
      waiting(false);
    }
  }
  useEffect(() => {
    if (!person || !required) return;
    const controller = new AbortController();
    choices(undefined);
    message("");
    apiFetch<{ prescriptions: Rx[] }>(root + "customers/", {
      method: "POST",
      signal: controller.signal,
      body: JSON.stringify({ branch, customer: person.id }),
    })
      .then((data) => {
        if (!controller.signal.aborted) choices(data.prescriptions);
      })
      .catch(() => {
        if (!controller.signal.aborted)
          message(
            t(
              "Try selecting the customer again.",
              "مشتری را دوباره انتخاب کنید.",
              "پېرودونکی بیا وټاکئ.",
            ),
          );
      });
    return () => controller.abort();
    // Only a customer or prescription requirement change should trigger a new request.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [branch, person, required]);
  const matches = rx?.filter((r) =>
    needed.every((l) =>
      r.covers.some((c) => c.product === l.pack.id && c.quantity >= Number(l.quantity)),
    ),
  );
  return (
    <div className="ct-customer">
      {!required && !person && (
        <button className="ct-link" type="button" onClick={() => toggle(!expand)}>
          <StaffIcon name="account" size={17} />
          {expand
            ? t("Use anonymous sale", "فروش بدون نام مشتری", "بې نومه پلور")
            : t("Choose customer (optional)", "انتخاب مشتری (اختیاری)", "پېرودونکی وټاکئ (اختیاري)")}
        </button>
      )}
      {required && <h3>{t("Verify prescription", "بررسی نسخه", "د نسخې تایید")}</h3>}
      {visible &&
        (!person ? (
          <>
            <label>
              {t("Customer name or phone", "نام یا شمارهٔ مشتری", "د پېرودونکي نوم یا شمېره")}
              <div className="ct-search-row">
                <input
                  type="search"
                  value={term}
                  autoComplete="off"
                  maxLength={100}
                  onChange={(e) => {
                    query(e.target.value);
                    results(undefined);
                  }}
                  onKeyDown={(e) => {
                    if (e.key === "Enter") {
                      e.preventDefault();
                      if (!busy && term.trim().length >= 3) void find();
                    }
                  }}
                />
                <button
                  type="button"
                  className="ops-btn"
                  disabled={busy || term.trim().length < 3}
                  onClick={find}
                >
                  {t("Search", "جستجو", "لټون")}
                </button>
              </div>
            </label>
            {list?.length === 0 && (
              <p>{t("No customers found", "مشتری یافت نشد", "پېرودونکی ونه موندل شو")}</p>
            )}
            {list?.map((c) => (
              <button
                key={c.id}
                type="button"
                className="ct-pack"
                onClick={() => {
                  set({ customer: c, rx: "" });
                  results(undefined);
                  query("");
                }}
              >
                {c.name} <bdi>{c.phone}</bdi>
              </button>
            ))}
          </>
        ) : (
          <>
            <div className="ct-row">
              <bdi>
                {person.name} · {person.phone}
              </bdi>
              <button
                type="button"
                className="ct-link"
                onClick={() => {
                  set({ customer: null, rx: "" });
                  choices(undefined);
                }}
              >
                {t("Change", "تغییر", "بدلول")}
              </button>
            </div>
            {required &&
              (matches?.length === 0 ? (
                <p role="alert">
                  {t(
                    "No approved prescription covers the selected products and quantities.",
                    "برای محصولات و تعداد انتخابی نسخهٔ تأییدشده موجود نیست.",
                    "د دغو توکو او شمېر لپاره تایید شوې نسخه نشته.",
                  )}
                </p>
              ) : (
                <label>
                  {t("Approved prescription", "نسخهٔ تأییدشده", "تایید شوې نسخه")}
                  <select
                    required
                    value={matches?.some((m) => m.id === basket.rx) ? basket.rx : ""}
                    onChange={(e) => set({ rx: e.target.value })}
                  >
                    <option value="">
                      {t(
                        "Select a valid prescription",
                        "نسخهٔ معتبر را انتخاب کنید",
                        "معتبره نسخه وټاکئ",
                      )}
                    </option>
                    {matches?.map((p, i) => (
                      <option value={p.id} key={p.id}>
                        {i + 1} · {p.expires.slice(0, 10)} ·{" "}
                        {p.covers.map((c) => c.name + " × " + c.quantity).join(", ")}
                      </option>
                    ))}
                  </select>
                </label>
              ))}
          </>
        ))}
      {error && <p role="alert">{error}</p>}
    </div>
  );
}

function Editor({
  mode,
  branch,
  config,
  initial,
  reset,
  lock,
}: {
  mode: Mode;
  branch: Branch;
  config: Config;
  initial?: Pack;
  reset: () => void;
  lock: (x: boolean) => void;
}) {
  const t = useStaffText();
  const purchase = mode === "PURCHASE";
  const [basket, change] = useState<Basket>(() =>
    initial ? { ...empty, lines: [make(initial)] } : empty,
  );
  const set = (patch: Partial<Basket>) => change((old) => ({ ...old, ...patch }));
  const lines = basket.lines;
  const [method, pay] = useState("CASH"),
    [cash, paid] = useState("");
  const { submit, last, busy, error, recovered } = usePosting(branch.id + "." + mode);
  const closed = !purchase && !config.open;
  useEffect(() => {
    lock((lines.length > 0 && !last) || busy);
  }, [lines.length, lock, last, busy]);
  function add(p: Pack) {
    const existing = !purchase && lines.find((l) => l.pack.id === p.id);
    if (existing)
      patch(existing, { quantity: String(Math.min(p.available, Number(existing.quantity) + 1)) });
    else set({ lines: [...lines, make(p)], rx: "" });
  }
  function patch(line: Line, values: Partial<Line>) {
    set({ lines: lines.map((l) => (line === l ? { ...line, ...values } : l)), rx: "" });
  }
  const subtotal = lines.reduce(
    (n, l) => n + cents(purchase ? l.cost : l.pack.price) * Number(l.quantity),
    0,
  );
  const total = purchase
    ? subtotal
    : lines.reduce((n, l) => n + cents(linePrice(l)) * Number(l.quantity), 0);
  const received = method === "CASH" && cash ? cents(cash) : total;
  const short = received < total;
  async function save(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!lines.length || busy || last || closed || short) return;
    const f = new FormData(e.currentTarget);
    const items = lines.map((l) => ({
      product: l.pack.id,
      quantity: Number(l.quantity),
      unit: l.pack.unit,
      ...(purchase
        ? {
            unit_cost: l.cost,
            batch_number: l.batch,
            expiry_date: l.expiry || null,
            no_expiry: l.permanent,
          }
        : { expected_price: linePrice(l), offer: l.discount ? l.pack.offer?.id : null }),
    }));
    await submit(purchase ? "purchase" : "sale", {
      items,
      method,
      branch_id: branch.id,
      ...(purchase
        ? {
            supplier: f.get("supplier"),
            invoice: f.get("invoice"),
            purchased_on: f.get("date"),
            notes: f.get("notes"),
          }
        : {
            received: method === "CASH" && cash ? cash : null,
            payment_reference: f.get("reference") || "",
            customer_id: basket.customer?.id || null,
            prescription_id: basket.rx || null,
          }),
    });
  }
  if (last)
    return (
      <>
        {recovered && (
          <p className="ct-warning" role="status">
            {t(
              "The previous request succeeded. Check its receipt below. No new entry was created.",
              "درخواست قبلی ثبت شده است. رسید آن را در زیر بررسی کنید. ثبت تازه انجام نشد.",
              "مخکینۍ غوښتنه ثبت شوې ده. لاندې رسید وګورئ. نوې معامله ونه ثبت شوه.",
            )}
          </p>
        )}
        <CounterReceipt receipt={last} reset={reset} />
      </>
    );
  return (
    <>
      {closed && (
        <p className="ct-warning">
          {t(
            "Walk-in sales are off. Only the owner can authorize activation.",
            "فروش حضوری غیرفعال است. فعال‌سازی به اجازهٔ مالک نیاز دارد.",
            "حضوري پلور بند دی. فعالول د مالک اجازه غواړي.",
          )}
        </p>
      )}
      <div className="ct-grid">
        <ProductPicker
          purchase={purchase}
          branch={branch.id}
          add={(p) => {
            if (!busy) add(p);
          }}
        />
        <form className="ops-box ct-ticket" onSubmit={save}>
          <fieldset disabled={busy}>
            <div className="ct-row">
              <h2>
                {purchase
                  ? t("Purchase details", "جزئیات خرید", "د پېرود جزیات")
                  : t("Sale details", "جزئیات فروش", "د پلور جزیات")}
              </h2>
              {lines.length > 0 && (
                <button
                  type="button"
                  className="ct-link"
                  onClick={() => {
                    change(empty);
                    paid("");
                    pay("CASH");
                  }}
                >
                  {t("Clear items", "حذف اقلام", "توکي لرې کړئ")}
                </button>
              )}
            </div>
            {!lines.length && (
              <div className="ct-empty">
                <StaffIcon name={purchase ? "inventory" : "cart"} size={29} />
                <p>
                  {t(
                    "Select a product to add it here.",
                    "یک محصول را برای افزودن انتخاب کنید.",
                    "د زیاتولو لپاره یو محصول وټاکئ.",
                  )}
                </p>
              </div>
            )}
            {lines.map((l) => (
              <LineEditor
                key={l.row}
                line={l}
                purchase={purchase}
                today={config.today}
                patch={(values) => patch(l, values)}
                remove={() => set({ lines: lines.filter((row) => row !== l), rx: "" })}
              />
            ))}
            {purchase ? (
              <div className="ct-fields two">
                <label>
                  {t("Purchase date", "تاریخ خرید", "د پېرود نېټه")}
                  <input
                    type="date"
                    name="date"
                    required
                    defaultValue={config.today}
                    max={config.today}
                  />
                </label>
                <label>
                  {t("Payment status", "وضعیت پرداخت", "د تادیې حالت")}
                  <select value={method} onChange={(e) => pay(e.target.value)}>
                    <option value="CASH">{t("Paid", "پرداخت شده", "ورکړل شوې")}</option>
                    <option value="CREDIT">{payment("CREDIT", t)}</option>
                  </select>
                </label>
                <label>
                  {t("Supplier (optional)", "تأمین‌کننده (اختیاری)", "عرضه کوونکی (اختیاري)")}
                  <input name="supplier" maxLength={180} />
                </label>
                <label>
                  {t("Invoice number (optional)", "شمارهٔ بل (اختیاری)", "د بل شمېره (اختیاري)")}
                  <input name="invoice" maxLength={100} />
                </label>
                <label className="wide">
                  {t("Notes (optional)", "یادداشت (اختیاری)", "یادښت (اختیاري)")}
                  <input name="notes" maxLength={500} />
                </label>
              </div>
            ) : (
              <>
                <CustomerField branch={branch.id} basket={basket} set={set} />
                <div className="ct-fields two">
                  <label>
                    {t("Payment method", "روش پرداخت", "د تادیې لاره")}
                    <select value={method} onChange={(e) => pay(e.target.value)}>
                      <option value="CASH">{payment("CASH", t)}</option>
                      {branch.bank && <option value="BANK">{payment("BANK", t)}</option>}
                    </select>
                  </label>
                  {method === "CASH" ? (
                    <label>
                      {t("Cash received (AFN)", "پول دریافتی (؋)", "ترلاسه شوې نغدې (؋)")}
                      <input
                        type="number"
                        dir="ltr"
                        min="0.01"
                        step="0.01"
                        max="999999999999.99"
                        placeholder={(total / 100).toFixed(2)}
                        value={cash}
                        onChange={(e) => paid(e.target.value)}
                      />
                    </label>
                  ) : (
                    <label>
                      {t(
                        "Verified transfer reference",
                        "مرجع انتقال تأییدشده",
                        "د تایید شوي لېږد شمېره",
                      )}
                      <input name="reference" required maxLength={100} />
                    </label>
                  )}
                </div>
              </>
            )}
            <div className="ct-sums">
              {!purchase && (
                <>
                  <div className="ct-row">
                    <span>{t("Subtotal", "جمع اولیه", "لومړنی ټول")}</span>
                    <bdi>{afn(subtotal)}</bdi>
                  </div>
                  <div className="ct-row">
                    <span>{t("Discount", "تخفیف", "تخفیف")}</span>
                    <bdi>{afn(subtotal - total)}</bdi>
                  </div>
                </>
              )}
              <strong className="ct-row">
                <span>{t("Grand total", "مجموع کل", "ټولیزه بیه")}</span>
                <bdi>{afn(total)}</bdi>
              </strong>
              {!purchase && method === "CASH" && (
                <div className="ct-row">
                  <span>
                    {short
                      ? t("Still due", "باقی قابل پرداخت", "پاتې پور")
                      : t("Change due", "پول برگشتی", "پاتې پیسې")}
                  </span>
                  <bdi>{afn(Math.abs(received - total))}</bdi>
                </div>
              )}
            </div>
            {error && <p role="alert">{error}</p>}
            <button
              type="submit"
              className="ct-primary"
              disabled={busy || closed || short || total <= 0 || !lines.length}
            >
              <StaffIcon name={purchase ? "orders" : "wallet"} />
              {busy
                ? t("Saving…", "در حال ثبت…", "ثبتېږي…")
                : purchase
                  ? t("Save Purchase", "ثبت خرید", "پېرود ثبتول")
                  : t("Complete Sale", "تکمیل فروش", "پلور بشپړول")}
            </button>
          </fieldset>
        </form>
      </div>
    </>
  );
}
