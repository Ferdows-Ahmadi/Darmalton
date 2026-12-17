"use client";

import Link from "next/link";
import { useState, type FormEvent } from "react";
import { apiFetch } from "@/lib/api";
import { useStaffText } from "./worklist";
import { useStaffProfile } from "./StaffShell";
import { Supplier } from "./UnifiedForm";
import {
  Badges,
  Photo,
  endpoint,
  labels,
  failure,
  type Detail,
  type Lot,
  type Product,
  type Open,
  type T,
} from "./UnifiedCommon";
import css from "./Unified.module.css";

function statuses(t: T): Record<string, string> {
  return {
    PENDING: t("Verification needed", "نیاز به تأیید", "تایید غواړي"),
    APPROVED: t("Verified", "تأیید شده", "تایید شوی"),
    QUARANTINED: t("Quarantined", "قرنطین", "قرنطین"),
    REJECTED: t("Rejected", "رد شده", "رد شوی"),
    PURCHASE: t("Purchase", "خرید", "پېر"),
    SALE: t("Sale", "فروش", "پلور"),
    CUSTOMER_RETURN: t("Customer return", "برگشت از مشتری", "د پېرودونکي راستنول"),
    SUPPLIER_RETURN: t("Supplier return", "برگشت به تأمین‌کننده", "عرضه کوونکي ته ستنول"),
    EXPIRY: t("Expired stock", "موجودی منقضی", "وخت تېره زېرمه"),
    DAMAGE: t("Damage", "ضایعات", "زیان"),
    ADJUSTMENT: t("Adjustment", "اصلاح", "سمون"),
    STOCK_VERIFICATION: t("Physical count", "شمارش فزیکی", "فزیکي شمېر"),
    COUNT: t("Correct physical count", "اصلاح شمارش فزیکی", "فزیکي شمېر سمول"),
    APPROVE: t("Verify and release", "تأیید برای فروش", "د پلور تایید"),
    QUARANTINE: t("Quarantine", "قرنطین", "قرنطین"),
    REJECT: t("Reject batch", "رد بچ", "بسته ردول"),
    RECALL: t("Recall batch", "جمع‌آوری بچ", "بسته راټولول"),
  };
}

export function Batches({ item, open }: { item: Product; open: Open }) {
  const t = useStaffText(),
    l = labels(t),
    state = statuses(t);
  return (
    <div className={css.section}>
      {item.batches.map((b) => (
        <article className={css.lot} key={b.id}>
          <div>
            <small>{l.batch}</small>
            <strong>
              <bdi>{b.batch}</bdi>
            </strong>
          </div>
          <div>
            <small>{l.expiry}</small>
            <bdi>{b.expiry || "—"}</bdi>
          </div>
          <div>
            <small>{l.physical}</small>
            {b.physical ?? "—"} <bdi>{item.selling_unit}</bdi>
          </div>
          <div>
            <small>{t("Reserved", "رزرو شده", "ساتل شوی")}</small>
            {b.reserved}
          </div>
          <div>
            <small>
              {l.purchase_cost} / {l.selling_price}
            </small>
            <bdi>
              {b.purchase_price} / {b.selling_price}
            </bdi>
          </div>
          <span className={b.expired || b.recalled ? css.red : ""}>
            {b.historical
              ? t("Historical record", "سابقه قبلی", "پخوانی ثبت")
              : b.expired
                ? l.expired
                : b.recalled
                  ? state.RECALL
                  : state[b.status]}
          </span>
          {!b.historical && (
            <button type="button" className="ops-btn" onClick={() => open("stock", item.id, b.id)}>
              {l.stock}
            </button>
          )}
        </article>
      ))}
      {!!item.held && (
        <Link className="ops-link" href={"/staff/sales?kind=PURCHASE&held=1&product=" + item.id}>
          {l.pending} · {item.held} · {t("Complete receipt", "تکمیل رسید", "رسید بشپړول")}
        </Link>
      )}
      {!item.batches.length && !item.held && (
        <p>{t("No batches recorded", "تا حال بچ ثبت نشده است", "تر اوسه بسته نه ده ثبت شوې")}</p>
      )}
    </div>
  );
}

export function ProductInfo({ item, open, history }: { item: Detail; open: Open; history: boolean }) {
  const { access } = useStaffProfile();
  const t = useStaffText(),
    l = labels(t),
    state = statuses(t);
  const facts = [
    [l.category, item.category],
    [l.manufacturer, item.manufacturer],
    [l.strength, item.strength],
    [l.pack_size, item.pack_size],
    [l.selling_unit, item.selling_unit],
    [l.barcode, item.barcode],
    [
      l.classification,
      item.classification === "prescription"
        ? t("Required", "ضروری", "اړینه")
        : item.classification === "non_prescription"
          ? t("Not required", "ضرورت نیست", "اړینه نه ده")
          : l.pending,
    ],
    [l.selling_price, item.selling_price],
    [l.count, item.available],
  ];
  return (
    <div className={css.inner}>
      <div className={css.actions}>
        {item.photos.length ? (
          item.photos.map((ref) => (
            <a
              key={ref}
              href={"/api/backend/staff/products?photo=" + encodeURIComponent(ref)}
              aria-label={l.photos}
              target="_blank"
              rel="noopener noreferrer"
            >
              <Photo refId={ref} large />
            </a>
          ))
        ) : (
          <Photo large />
        )}
        <div>
          <h2 dir="auto">{item.name}</h2>
          <Badges item={item} />
        </div>
        {!item.flags.includes("inactive") && (
          <button className="ops-btn" onClick={() => open("edit", item.id)}>
            {l.edit}
          </button>
        )}
      </div>
      {!history && (
        <>
          {item.proposed && item.active && (
            <p className={css.note}>
              {t("Listed product", "محصول در فهرست عمومی", "عام توکی")} · <bdi>{item.listed_name}</bdi> ·{" "}
              {t(
                "Changes awaiting verification",
                "تغییرات در انتظار تأیید",
                "بدلونونه تایید ته منتظر دي",
              )}
            </p>
          )}
          <dl className={css.facts}>
            {facts
              .filter(([, v]) => v !== null && v !== "")
              .map(([k, v]) => (
                <div key={k}>
                  <dt>{k}</dt>
                  <dd>
                    <bdi>{v}</bdi>
                  </dd>
                </div>
              ))}
          </dl>
          {item.fields.description && <p dir="auto">{item.fields.description}</p>}
          {item.missing.length > 0 && (
            <p className={css.note}>
              {l.incomplete} · {item.missing.map((k) => l[k] || l.name).join("، ")}
            </p>
          )}
          {item.linked && item.available !== null && !item.flags.includes("inactive") && (
            <div className={css.actions}>
              <Link className="ops-btn primary" href={"/staff/purchase?product=" + item.id}>
                {l.purchase}
              </Link>
              {!!item.available && access.counter_open && (
                <Link className="ops-btn" href={"/staff/sale?product=" + item.id}>
                  {l.sale}
                </Link>
              )}
            </div>
          )}
        </>
      )}
      {item.available !== null && (
        <>
          <Batches item={item} open={open} />
          <h3>{l.history}</h3>
          {item.history.length ? (
            <div className={css.wrap}>
              <table className={css.table}>
                <thead>
                  <tr>
                    <th>{t("Date", "تاریخ", "نېټه")}</th>
                    <th>{l.batch}</th>
                    <th>{l.actions}</th>
                    <th>{l.quantity}</th>
                    <th>{t("Balance", "باقی‌مانده", "پاتې")}</th>
                    <th>{l.notes}</th>
                  </tr>
                </thead>
                <tbody>
                  {item.history.map((r, i) => (
                    <tr key={i}>
                      <td>
                        <bdi>{r.created_at.slice(0, 10)}</bdi>
                      </td>
                      <td>{r.batch__batch_number}</td>
                      <td>{state[r.transaction_type] || state.ADJUSTMENT}</td>
                      <td>
                        <bdi>
                          {r.direction === "DEDUCTION" ? "−" : r.direction === "ADDITION" ? "+" : ""}
                          {r.quantity}
                        </bdi>
                      </td>
                      <td>{r.resulting_quantity}</td>
                      <td dir="auto">{r.notes}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : (
            <p>
              {t(
                "No recorded movements",
                "هنوز تغییر موجودی ثبت نشده است",
                "د زېرمې بدلون نه دی ثبت شوی",
              )}
            </p>
          )}
        </>
      )}
      {!history && <Supplier item={item} />}
    </div>
  );
}

export function StockForm({
  item,
  batch,
  branch,
  busy,
  setBusy,
  done,
}: {
  item: Detail;
  batch?: string;
  branch: string;
  busy: boolean;
  setBusy: (v: boolean) => void;
  done: () => void;
}) {
  const t = useStaffText(),
    l = labels(t),
    state = statuses(t);
  const lots = item.batches.filter((b) => !b.historical);
  const [id, choose] = useState(batch || lots[0]?.id);
  const selected = lots.find((b) => b.id === id);
  const [operation, select] = useState("COUNT"),
    [error, fail] = useState("");
  if (!selected)
    return (
      <div className={css.inner}>
        <p>
          {t(
            "No editable batch yet. Record a purchase first.",
            "بچ قابل تغییر موجود نیست. نخست خرید را ثبت کنید.",
            "وړ بسته نشته. لومړی پېر ثبت کړئ.",
          )}
        </p>
        {item.linked && (
          <Link className="ops-btn" href={"/staff/purchase?product=" + item.id}>
            {l.purchase}
          </Link>
        )}
      </div>
    );
  const operations = ["COUNT", "DAMAGE", "QUARANTINE", "RECALL", "REJECT"];
  if (selected.expired) operations.push("EXPIRY");
  if (
    !selected.expired &&
    !selected.recalled &&
    ["PENDING", "QUARANTINED"].includes(selected.status) &&
    item.active &&
    item.classification !== "unverified"
  )
    operations.push("APPROVE");
  async function save(e: FormEvent<HTMLFormElement>, lot: Lot) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    fail("");
    const form = new FormData(e.currentTarget);
    try {
      await apiFetch(endpoint + item.id + "/", {
        method: "POST",
        body: JSON.stringify({
          action: "stock",
          operation,
          branch: branch || null,
          signature: item.signature,
          batch_id: lot.id,
          reserved: lot.reserved,
          quantity: Number(form.get("quantity") || 0),
          notes: form.get("notes"),
          reference: form.get("reference") || "",
        }),
      });
      done();
    } catch (e) {
      fail(failure(e, t));
    } finally {
      setBusy(false);
    }
  }
  return (
    <form onSubmit={(e) => save(e, selected)} className={css.form}>
      <div className={css.inner}>
        <h3 dir="auto">
          {item.name} · {item.selling_unit}
        </h3>
        <div className={css.fields}>
          <label>
            {l.batch}
            <select
              value={selected.id}
              onChange={(e) => {
                choose(e.target.value);
                select("COUNT");
              }}
            >
              {lots.map((b) => (
                <option key={b.id} value={b.id}>
                  {b.batch} · {b.expiry || "—"} · {state[b.status]}
                </option>
              ))}
            </select>
          </label>
          <label>
            {l.actions}
            <select value={operation} onChange={(e) => select(e.target.value)}>
              {operations.map((op) => (
                <option key={op} value={op}>
                  {state[op]}
                </option>
              ))}
            </select>
          </label>
          {["COUNT", "DAMAGE", "EXPIRY"].includes(operation) && (
            <label>
              {operation === "COUNT"
                ? t(
                    "Physical count including reserved units",
                    "شمارش فزیکی با تعداد رزرو شده",
                    "د ساتل شوو په ګډون فزیکي شمېر",
                  )
                : l.quantity}
              <input
                name="quantity"
                type="number"
                key={selected.id + operation}
                required
                min={operation === "COUNT" ? selected.reserved : 1}
                max={operation === "COUNT" ? 10000000 : (selected.quantity ?? 0)}
                defaultValue={operation === "COUNT" ? (selected.physical ?? "") : ""}
              />
            </label>
          )}
          {operation === "RECALL" && (
            <label>
              {t("Recall reference", "مرجع جمع‌آوری", "حواله")}
              <input required name="reference" maxLength={100} />
            </label>
          )}
          <label>
            {l.notes}
            <input required name="notes" maxLength={460} />
          </label>
        </div>
        <p>
          {l.physical} · {selected.physical ?? "—"} / {t("Reserved", "رزرو شده", "ساتل شوی")} ·{" "}
          {selected.reserved}
        </p>
      </div>
      <footer className={css.footer}>
        {error && <span role="alert">{error}</span>}
        <button className="ops-btn primary" disabled={busy}>
          {l.save}
        </button>
      </footer>
    </form>
  );
}
