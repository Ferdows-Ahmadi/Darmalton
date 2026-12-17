"use client";
import Link from "next/link";
import { useState, type FormEvent } from "react";
import { apiFetch } from "@/lib/api";
import { useStaffText, useWorklist } from "./worklist";
import {
  BranchPicker,
  formatted,
  KindName,
  MissingBranch,
  payment,
  problem,
  root,
  usePosting,
  type Config,
  type History,
  type Receipt,
  type T,
  type Kind,
} from "./CounterShared";
import "./counter.css";

export type HistoryFilters = {
  id?: string;
  kind?: string;
  branch?: string;
  product?: string;
  held?: string;
  start?: string;
  end?: string;
  offers?: string;
  customer?: string;
};
const kindName = (kind: Kind, t: T) =>
  kind === "PURCHASE"
    ? t("Purchase", "خرید", "پېرود")
    : kind === "REFUND"
      ? t("Refund", "بازپرداخت", "بېرته تادیه")
      : t("In-store sale", "فروش حضوری", "حضوري پلور");
const receiptUrl = (id: string) => "/staff/sales?id=" + id;
function Finish({ line, done }: { line: Receipt["lines"][number]; done: (r: Receipt) => void }) {
  const t = useStaffText();
  const [busy, posting] = useState(false),
    [warning, tell] = useState("");
  async function save(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (busy) return;
    posting(true);
    tell("");
    const data = Object.fromEntries(new FormData(e.currentTarget));
    try {
      done(
        await apiFetch<Receipt>(root + "complete/", {
          method: "POST",
          body: JSON.stringify({ ...data, line_id: line.id }),
        }),
      );
    } catch (e) {
      tell(problem(e, t));
    } finally {
      posting(false);
    }
  }
  return (
    <form className="ct-fields two ct-noprint" onSubmit={save}>
      <label>
        {t("Batch number", "شمارهٔ بچ", "د جوپې شمېره")}
        <input
          name="batch_number"
          required
          maxLength={100}
          defaultValue={line.batch_number}
          readOnly={!!line.batch_number}
        />
      </label>
      <label>
        {t("Expiry date", "تاریخ انقضا", "د پای نېټه")}
        <input
          name="expiry_date"
          type="date"
          required
          defaultValue={line.expiry_date || ""}
          readOnly={!!line.expiry_date}
        />
      </label>
      {warning && (
        <p role="alert" className="wide">
          {warning}
        </p>
      )}
      <button type="submit" className="ops-btn wide" disabled={busy}>
        {t(
          "Verify batch & receive into stock",
          "تأیید بچ و افزودن به موجودی",
          "جوپه تایید او زېرمې ته یې زیاته کړئ",
        )}
      </button>
    </form>
  );
}

function Return({ doc, done }: { doc: Receipt; done: (r: Receipt) => void }) {
  const t = useStaffText();
  const { submit, busy, error } = usePosting("refund." + doc.id);
  async function save(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const result = await submit("refund", {
      branch_id: doc.branch,
      original_id: doc.id,
      ...Object.fromEntries(new FormData(e.currentTarget)),
    });
    if (result) done(result);
  }
  return (
    <details className="ct-noprint">
      <summary>
        {t("Return and refund this sale", "برگشت و بازپرداخت فروش", "پلور بېرته اخستل او تادیه")}
      </summary>
      <form className="ct-customer" onSubmit={save}>
        <p>
          {t(
            "Return all items to quarantine. Record the refund only after returning payment.",
            "همهٔ اقلام برگشتی قرنطین می‌شوند. نخست وجه را به مشتری برگردانید.",
            "ټول توکي قرنطین ته ځي. له پیسو بېرته ورکولو وروسته ثبت وکړئ.",
          )}
        </p>
        <label>
          {t("Return reason", "دلیل برگشت", "د بېرته ورکولو لامل")}
          <input name="notes" required maxLength={500} />
        </label>
        {doc.method === "BANK" && (
          <label>
            {t("Refund transfer reference", "مرجع بازپرداخت بانکی", "د بېرته لېږد شمېره")}
            <input required name="payment_reference" maxLength={100} />
          </label>
        )}
        <label className="inline">
          <input type="checkbox" required />
          {t(
            "All items received and payment returned",
            "تمام اقلام تحویل و مبلغ بازپرداخت شد",
            "ټول توکي ترلاسه او پیسې بېرته ورکړل شوې",
          )}
        </label>
        {error && <p role="alert">{error}</p>}
        <button type="submit" className="ops-btn" disabled={busy}>
          {t("Record refund", "ثبت بازپرداخت", "بېرته تادیه ثبتول")} <bdi>{formatted(doc.total)}</bdi>
        </button>
      </form>
    </details>
  );
}

export function CounterReceipt({ receipt, reset }: { receipt: Receipt; reset?: () => void }) {
  const t = useStaffText();
  const [doc, change] = useState(receipt);
  const sale = doc.kind === "SALE";
  const purchase = doc.kind === "PURCHASE";
  return (
    <section className="ops-box ct-receipt">
      <div className="ct-row">
        <div>
          <h2>
            <bdi>{doc.branch_name}</bdi> · {kindName(doc.kind, t)}
          </h2>
          <time dateTime={doc.at}>
            <bdi>{doc.date}</bdi>
          </time>
        </div>
        <div className="ct-right">
          <strong>
            <bdi>{doc.reference}</bdi>
          </strong>
          <p>{payment(doc.method, t)}</p>
        </div>
      </div>
      {doc.original && (
        <p>
          {t("Original sale", "فروش اصلی", "اصلي پلور")} <bdi>{doc.original}</bdi>
        </p>
      )}
      {doc.refunded && <p role="status">{t("Refunded in full", "بازپرداخت کامل", "بشپړه تادیه شوې")}</p>}
      {purchase && (doc.supplier || doc.invoice) && (
        <p>{[doc.supplier, doc.invoice].filter(Boolean).join(" · ")}</p>
      )}
      {doc.lines.map((l) => (
        <div key={l.id} className="ct-line">
          <div className="ct-row">
            <div>
              <strong>
                <bdi>{l.name}</bdi>
              </strong>{" "}
              ·{" "}
              <bdi>
                {l.quantity} {l.unit} × {formatted(l.unit_price)}
              </bdi>
              {(l.batch_number || l.expiry_date) && (
                <small>
                  <bdi>{[l.batch_number, l.expiry_date].filter(Boolean).join(" · ")}</bdi>
                </small>
              )}
            </div>
            <bdi>{formatted(l.amount)}</bdi>
          </div>
          {purchase && (l.held || l.blocked) && (
            <p className="ct-warning">
              {l.held
                ? t(
                    "On hold until the batch and expiry are verified.",
                    "تا تأیید بچ و انقضا، فروش ممکن نیست.",
                    "د جوپې او پای تر تایید پورې پلور بند دی.",
                  )
                : t(
                    "Received. This batch is not available for sale.",
                    "خرید ثبت شد. این بچ قابل فروش نیست.",
                    "پېرود ثبت شو. دا جوپه د پلور وړ نه ده.",
                  )}
            </p>
          )}
          {purchase && l.held && doc.can_finish && <Finish line={l} done={change} />}
        </div>
      ))}
      <div className="ct-sums">
        {Number(doc.discount) > 0 && (
          <>
            <div className="ct-row">
              <span>{t("Subtotal", "جمع اولیه", "لومړنی ټول")}</span>
              <bdi>{formatted(doc.subtotal)}</bdi>
            </div>
            <div className="ct-row">
              <span>{t("Discount", "تخفیف", "تخفیف")}</span>
              <bdi>{formatted(doc.discount)}</bdi>
            </div>
          </>
        )}
        <strong className="ct-row">
          <span>{t("Grand total", "مجموع کل", "ټولیزه بیه")}</span>
          <bdi>{formatted(doc.total)}</bdi>
        </strong>
        {sale && doc.method === "CASH" && (
          <>
            <div className="ct-row">
              <span>{t("Cash received", "پول دریافتی", "ترلاسه شوې نغدې")}</span>
              <bdi>{formatted(doc.received)}</bdi>
            </div>
            <div className="ct-row">
              <span>{t("Change due", "پول برگشتی", "پاتې پیسې")}</span>
              <bdi>{formatted(doc.change)}</bdi>
            </div>
          </>
        )}
      </div>
      {doc.notes && <p>{doc.notes}</p>}
      <div className="ct-tools ct-noprint">
        <button className="ct-primary" type="button" onClick={() => window.print()}>
          {t("Print or save PDF", "چاپ یا ذخیرهٔ PDF", "چاپ یا PDF ساتل")}
        </button>
        {reset && (
          <button type="button" className="ops-btn" onClick={reset}>
            {purchase
              ? t("New purchase", "خرید جدید", "نوی پېرود")
              : t("New sale", "فروش جدید", "نوی پلور")}
          </button>
        )}
        <Link className="ct-link" href={"/staff/sales?kind=" + doc.kind}>
          {t("History", "سوابق", "مخینه")}
        </Link>
      </div>
      {doc.can_refund && <Return doc={doc} done={change} />}
    </section>
  );
}

function ReceiptScreen({ id }: { id: string }) {
  const t = useStaffText();
  const { data, failed } = useWorklist<Receipt>(root + "receipt/" + encodeURIComponent(id) + "/", 0);
  return failed ? (
    <MissingBranch />
  ) : data ? (
    <CounterReceipt receipt={data} />
  ) : (
    <p>{t("Loading…", "در حال بارگذاری…", "را اخلي…")}</p>
  );
}

type Offer = {
  id: string;
  branch: string;
  product: string;
  name: string;
  version: string;
  enabled: boolean;
  reduction: string;
  until: string;
};
function Offers({ branch }: { branch: string }) {
  const t = useStaffText();
  const [version, refresh] = useState(0),
    [busy, setBusy] = useState(false),
    [error, message] = useState("");
  const { data, failed } = useWorklist<{ offers: Offer[] }>(root + "offers/", version);
  async function change(o: Offer) {
    if (busy) return;
    message("");
    setBusy(true);
    try {
      await apiFetch(root + "offers/", {
        method: "POST",
        body: JSON.stringify({
          branch_id: branch,
          offer_id: o.id,
          version: o.version,
          enabled: !o.enabled,
        }),
      });
      refresh((v) => v + 1);
    } catch (e) {
      message(problem(e, t));
    } finally {
      setBusy(false);
    }
  }
  const visible = data?.offers.filter((o) => o.branch === branch);
  return (
    <details open className="ops-box">
      <summary>{t("In-store discounts", "تخفیف‌های فروش حضوری", "د حضوري پلور تخفیفونه")}</summary>
      <p>
        {t(
          "Allow selected website discounts at the counter. Reapprove after any change.",
          "تخفیف‌های وب‌سایت را برای فروش حضوری انتخاب کنید. پس از هر تغییر دوباره تأیید کنید.",
          "د وېبپاڼې تخفیفونه د حضوري پلور لپاره وټاکئ. له بدلون وروسته بیا تایید کړئ.",
        )}
      </p>
      {failed && <MissingBranch />}
      {error && <p role="alert">{error}</p>}
      {visible?.map((o) => (
        <label className="inline" key={o.id}>
          <input type="checkbox" checked={o.enabled} disabled={busy} onChange={() => change(o)} />
          {o.name} · {o.product} ·{" "}
          <bdi>
            {o.reduction} · {o.until.slice(0, 10)}
          </bdi>
        </label>
      ))}
      {visible?.length === 0 && <p>{t("No scheduled offers", "تخفیفی تنظیم نشده", "تخفیف نشته")}</p>}
      <Link className="ct-link" href="/staff/promotions">
        {t("Manage discounts", "تنظیم تخفیف‌ها", "تخفیفونه سمول")}
      </Link>
    </details>
  );
}

function List({ filters, config }: { filters: HistoryFilters; config: Config }) {
  const t = useStaffText();
  const [params, set] = useState<HistoryFilters>(filters);
  const [q, find] = useState("");
  const [page, go] = useState(1);
  const branch =
    config.branches.find((b) => b.id === params.branch) ||
    config.branches.find((b) => (filters.offers ? b.finance : b.preferred)) ||
    config.branches[0];
  const fields = new URLSearchParams({ search: q.trim(), page: String(page) });
  if (branch) fields.set("branch", branch.id);
  for (const k of ["kind", "start", "end", "customer", "product", "held"] as const)
    if (params[k]) fields.set(k, params[k]);
  const { data, failed } = useWorklist<History>(branch ? root + "history/?" + fields : "", 0);
  if (!branch) return <MissingBranch />;
  const update = (change: Partial<HistoryFilters>) => {
    set({ ...params, ...change });
    go(1);
  };
  return (
    <>
      <div className="ct-tools">
        <BranchPicker branches={config.branches} id={branch.id} change={(v) => update({ branch: v })} />
        {branch.clinical && (
          <>
            <Link href={"/staff/sale?branch=" + branch.id} className="ct-link">
              <KindName kind="SALE" />
            </Link>
            <Link href={"/staff/purchase?branch=" + branch.id} className="ct-link">
              <KindName kind="PURCHASE" />
            </Link>
          </>
        )}
        {branch.finance && !params.offers && (
          <button type="button" className="ct-link" onClick={() => update({ offers: "1" })}>
            {t("In-store discounts", "تخفیف فروش حضوری", "د پلور تخفیفونه")}
          </button>
        )}
      </div>
      {branch.finance && params.offers && <Offers branch={branch.id} />}
      <section className="ops-box">
        <div className="ops-filters">
          <label>
            {t("Search", "جستجو", "لټون")}
            <input
              type="search"
              maxLength={100}
              value={q}
              placeholder={t("Receipt, product or invoice", "رسید، محصول یا بل", "رسید، محصول یا بل")}
              onChange={(e) => {
                find(e.target.value);
                go(1);
              }}
            />
          </label>
          <label>
            {t("Type", "نوع", "ډول")}
            <select
              value={params.kind || ""}
              onChange={(e) => update({ kind: e.target.value, held: undefined })}
            >
              <option value="">{t("All", "همه", "ټول")}</option>
              {(["SALE", "PURCHASE", "REFUND"] as const).map((k) => (
                <option key={k} value={k}>
                  {kindName(k, t)}
                </option>
              ))}
            </select>
          </label>
          <label>
            {t("From", "از", "له")}
            <input
              type="date"
              value={params.start || ""}
              max={params.end}
              onChange={(e) => update({ start: e.target.value })}
            />
          </label>
          <label>
            {t("To", "تا", "تر")}
            <input
              type="date"
              value={params.end || ""}
              min={params.start}
              onChange={(e) => update({ end: e.target.value })}
            />
          </label>
          <button
            className="ct-link"
            type="button"
            onClick={() => {
              set({ branch: branch.id });
              find("");
              go(1);
            }}
          >
            {t("Clear filters", "پاک‌کردن فلترها", "چاڼ لرې کړئ")}
          </button>
        </div>
        {(!params.kind || params.kind === "PURCHASE") && (
          <label className="inline">
            <input
              type="checkbox"
              checked={!!params.held}
              onChange={(e) => update({ held: e.target.checked ? "1" : undefined })}
            />
            {t(
              "Awaiting batch or expiry details",
              "در انتظار شمارهٔ بچ یا تاریخ انقضا",
              "د جوپې یا پای نېټې ته په تمه",
            )}
          </label>
        )}
        {failed && <MissingBranch failed />}
        {data?.results.length === 0 && (
          <p>{t("No matching receipts", "رسیدی یافت نشد", "رسید ونه موندل شو")}</p>
        )}
        {data?.results.map((row) => (
          <Link className="ct-pack" key={row.id} href={receiptUrl(row.id)}>
            <span>
              <strong>
                {kindName(row.kind, t)} · <bdi>{row.reference}</bdi>
              </strong>
              <small>
                <bdi>{[row.date, row.supplier, row.invoice].filter(Boolean).join(" · ")}</bdi>
              </small>
            </span>
            <span className="ct-right">
              <strong>
                <bdi>{formatted(row.total)}</bdi>
              </strong>
              <small>
                {row.refunded
                  ? t("Refunded", "بازپرداخت شد", "بېرته ورکړل شوې")
                  : payment(row.method, t)}
              </small>
            </span>
          </Link>
        ))}
        {(page > 1 || data?.more) && (
          <div className="work-actions">
            <button disabled={page === 1} onClick={() => go(page - 1)}>
              {t("Previous", "قبلی", "مخکینی")}
            </button>
            {page}
            <button disabled={!data?.more} onClick={() => go(page + 1)}>
              {t("Next", "بعدی", "بل")}
            </button>
          </div>
        )}
      </section>
    </>
  );
}

export function CounterHistory({ filters }: { filters: HistoryFilters }) {
  const t = useStaffText();
  const { data, failed } = useWorklist<Config>(root + "context/", 0);
  return (
    <div className="ops-page counter">
      <div className="ops-heading ct-noprint">
        <h1>
          {filters.id
            ? t("Receipt", "رسید", "رسید")
            : t("In-store transactions", "معاملات حضوری", "حضوري راکړه ورکړه")}
        </h1>
        <Link href="/staff/orders" className="ct-link">
          {t("Orders", "سفارش‌ها", "سپارښتنې")}
        </Link>
      </div>
      {filters.id ? (
        <ReceiptScreen id={filters.id} key={filters.id} />
      ) : failed ? (
        <MissingBranch failed />
      ) : data ? (
        <List config={data} filters={filters} key={JSON.stringify(filters)} />
      ) : null}
    </div>
  );
}
