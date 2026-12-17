"use client";

import Link from "next/link";
import { useEffect, useState, type FormEvent } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { formatDateTime, formatMoney, formatNumber } from "@/lib/locale";
import { staffText } from "@/lib/staff-copy";
import { snapshotPack } from "@/lib/storefront";
import {
  availableTransitions,
  manualReceipt,
  orderStatuses,
  orderStatusLabel,
  staffHistoryNote,
  staffOrderLink,
} from "@/lib/staff-orders";
import type { Order, PageResult } from "@/lib/types";
import { useStaffProfile } from "./StaffShell";
import { StaffIcon } from "./StaffIcon";
import { Pages, useStaffText, useWorklist, useWorklistActions } from "./worklist";

type StaffOrder = Order & {
  assigned_delivery: boolean;
  courier_name: string;
  customer_id: string;
  customer_email: string;
  customer_phone: string | null;
  branch_id: string;
  branch_name: string;
};

function OrderDetails({ row, close, changed }: { row: StaffOrder; close: () => void; changed: () => void }) {
  const user = useStaffProfile();
  const { locale } = useLocale();
  const t = useStaffText();
  const local = (value: string) => staffText(locale, value);
  const label = (value: string) => orderStatusLabel(value, locale);
  const actions = useWorklistActions();
  const duties = useWorklist<{ branch_id: string; duty: string }[]>(
    user.access.dispatch || user.access.finance ? "operations/deliveries/context/" : "",
    0,
  );
  const transitions = availableTransitions(
    row,
    user.can_review_prescriptions === true,
    user.id === row.customer_id,
  );
  const receipt = manualReceipt(row, user, duties.data);
  const titles: Record<string, string> = {
    CONFIRMED: t("Confirm Order", "تأیید سفارش", "فرمایش تایید کړئ"),
    PREPARING: t("Prepare", "آماده‌سازی", "چمتو کول"),
    READY_FOR_DELIVERY: t("Ready for Pickup", "آماده تحویل", "اخیستلو ته چمتو"),
    CANCELLED: t("Cancel Order", "لغو سفارش", "فرمایش لغوه کړئ"),
    REJECTED: t("Reject Order", "رد سفارش", "فرمایش رد کړئ"),
    DELIVERED: t("Confirm delivery", "تأیید تحویل", "سپارل تایید کړئ"),
  };
  const dispatch = duties.data?.some((d) => d.duty === "DISPATCH" && d.branch_id === row.branch_id);
  const amount = formatMoney(row.grand_total, locale);
  const date = (value: string) => formatDateTime(value, locale, { timeZone: "Asia/Kabul" });
  const confirm = t("Confirm receipt", "تأیید دریافت پول", "د پیسو ترلاسه کول تایید کړئ");
  async function submit(event: FormEvent<HTMLFormElement>, payment: boolean) {
    event.preventDefault();
    const values = new FormData(event.currentTarget);
    const target = ((event.nativeEvent as SubmitEvent).submitter as HTMLButtonElement | null)?.value || "";
    if (actions.busy || (payment ? !receipt : !transitions.includes(target))) return;
    if (
      (payment || ["CANCELLED", "REJECTED"].includes(target)) &&
      !window.confirm(
        row.order_number +
          " · " +
          (payment ? confirm + " · " + amount : local("تأیید") + " · " + label(target)),
      )
    )
      return;
    const path = "staff/orders/" + row.id + "/" + (payment ? receipt : "transition") + "/";
    const body = payment
      ? { reference: values.get("reference") }
      : { status: target, note: values.get("note") };
    if (await actions.submit(path, body)) changed();
  }
  return (
    <section className="ops-page">
      <header className="ops-heading">
        <div>
          <small>
            {local("سفارش مشتری")} · {date(row.placed_at)}
          </small>
          <h1>
            <bdi>{row.order_number}</bdi>
          </h1>
        </div>
        <button className="ops-btn" disabled={actions.busy} onClick={close}>
          {local("بستن")}
        </button>
      </header>
      <article className="ops-box">
        <header className="ops-heading">
          <h2>{row.branch_name}</h2>
          <span className="ops-tag">{label(row.status)}</span>
        </header>
        <div>
          <bdi>{row.customer_email}</bdi> · <bdi>{row.customer_phone}</bdi>
          <p>
            {local("آدرس تحویل ثابت‌شده")} ·{" "}
            {Array.from(
              new Set(
                [
                  "recipient_name",
                  "recipient_phone",
                  "province",
                  "city",
                  "district",
                  "street_address",
                  "address_line_1",
                  "address_line_2",
                  "landmark",
                  "delivery_instructions",
                ]
                  .map((k) => row.delivery_address[k])
                  .filter(Boolean),
              ),
            ).join(" · ")}
          </p>
          <p>
            {local("مجوز نسخه")} ·{" "}
            {row.prescription_id ? label(row.prescription_status_snapshot) : local("بدون نسخه")}
          </p>
        </div>
        {row.items.map((item) => {
          const pack = snapshotPack(item.pack, locale, item);
          return (
            <div className="ops-row" key={item.id}>
              <div>
                <bdi>{pack.name}</bdi>
                <small>
                  <bdi>
                    {[pack.strength, pack.form, pack.pack, item.pack?.sku].filter(Boolean).join(" · ")}
                  </bdi>
                </small>
              </div>
              <span>
                {formatNumber(item.quantity, locale)} × {formatMoney(item.unit_price, locale)}
              </span>
              <strong>{formatMoney(item.line_total, locale)}</strong>
            </div>
          );
        })}
        <dl className="ops-totals">
          <div>
            <dt>{t("Items", "جمع اقلام", "د توکو بیه")}</dt>
            <dd>
              <bdi>{formatMoney(row.subtotal, locale)}</bdi>
            </dd>
          </div>
          <div>
            <dt>{t("Discount", "تخفیف", "تخفیف")}</dt>
            <dd>
              <bdi>{formatMoney(row.discount_total, locale)}</bdi>
            </dd>
          </div>
          <div>
            <dt>{t("Delivery fee", "هزینه تحویل", "د سپارلو لګښت")}</dt>
            <dd>
              <bdi>{formatMoney(row.delivery_fee, locale)}</bdi>
            </dd>
          </div>
        </dl>
        <div className="ops-heading">
          <span>
            {label(row.payment_method)} · {label(row.payment_status)}
          </span>
          <strong>{amount}</strong>
        </div>
        {row.assigned_delivery && (
          <p>
            {t("Courier", "پیک", "لېږدوونکی")} ·{" "}
            <bdi>{row.courier_name || t("Assigned", "تعیین شد", "ټاکل شوی")}</bdi>
          </p>
        )}
        {user.access.pharmacy && (
          <Link className="ops-link" href={staffOrderLink("/staff/inventory/ledger", row.order_number)}>
            {t(
              "Check inventory movements for this order",
              "بررسی تغییرات موجودی این سفارش",
              "د دې فرمایش د زېرمو بدلونونه وګورئ",
            )}
          </Link>
        )}
      </article>
      {receipt && (
        <form className="ops-box" onSubmit={(e) => submit(e, true)}>
          <h2>{confirm}</h2>
          <label>
            {t(
              "Verified bank or cash receipt number",
              "شماره رسید تأییدشده بانک یا نقدی",
              "د تایید شوي بانکي یا نغدي رسید شمېره",
            )}
            <input name="reference" dir="ltr" required maxLength={120} />
          </label>
          <label className="inline">
            <input type="checkbox" required />
            {t(
              "I independently verified receipt of",
              "دریافت این مبلغ را مستقلاً تأیید کردم",
              "د دې پیسو ترلاسه کول مې په خپلواکه توګه تایید کړل",
            )}{" "}
            · {amount}
          </label>
          <div>
            <button className="ops-btn primary" disabled={actions.busy}>
              {confirm}
            </button>
          </div>
        </form>
      )}
      {actions.message && <p role="alert">{actions.message}</p>}
      {transitions.length > 0 && (
        <form className="ops-box" onSubmit={(e) => submit(e, false)}>
          <label>
            {t("Note (optional)", "یادداشت اختیاری", "اختیاري یادښت")}
            <input name="note" maxLength={240} />
          </label>
          <div className="desk-links">
            {transitions.map((action) => (
              <button
                key={action}
                value={action}
                className={["CANCELLED", "REJECTED"].includes(action) ? "ops-btn" : "ops-btn primary"}
                disabled={actions.busy}
              >
                {titles[action]}
              </button>
            ))}
          </div>
        </form>
      )}
      <div className="desk-links">
        {dispatch && ["READY_FOR_DELIVERY", "OUT_FOR_DELIVERY"].includes(row.status) && (
          <Link className="ops-btn primary" href={"/staff/deliveries?order=" + row.id}>
            {row.assigned_delivery
              ? t("Manage delivery", "مدیریت تحویل", "د سپارلو مدیریت")
              : t("Assign Courier", "تعیین پیک", "لېږدوونکی وټاکئ")}
          </Link>
        )}
        {row.status === "DELIVERED" && (
          <Link className="ops-btn" href={staffOrderLink("/staff/returns", row.order_number)}>
            {t("Returns & refunds", "برگشت و بازپرداخت", "بېرته ستنول او تادیه")}
          </Link>
        )}
        {row.prescription_id && user.can_review_prescriptions && (
          <Link className="ops-btn" href="/staff/prescriptions">
            {t("Review prescriptions", "بررسی نسخه‌ها", "نسخې وګورئ")}
          </Link>
        )}
      </div>
      <section className="ops-box">
        <h2>{local("سابقه تغییرناپذیر")}</h2>
        <ol className="ops-feed">
          {row.status_history.map((item) => (
            <li key={item.id}>
              <strong>{label(item.to_status)}</strong>
              <small>
                {date(item.created_at)}
                {item.note && (
                  <>
                    {" "}
                    · <bdi>{staffHistoryNote(item.to_status, item.note, locale)}</bdi>
                  </>
                )}
              </small>
            </li>
          ))}
        </ol>
      </section>
    </section>
  );
}

export function StaffOrderManager({
  initialSearch = "",
  initialStatus = "",
  scope = "",
  customer = "",
  id = "",
}: {
  initialSearch?: string;
  initialStatus?: string;
  scope?: string;
  customer?: string;
  id?: string;
}) {
  const t = useStaffText();
  const { access } = useStaffProfile();
  const canSeeSales = access.finance || access.pharmacy;
  const { locale } = useLocale();
  const local = (value: string) => staffText(locale, value);
  const [search, setSearch] = useState(initialSearch);
  const [status, setStatus] = useState(initialStatus);
  const [page, setPage] = useState(1);
  const [revision, refresh] = useState(0);
  const [selected, select] = useState(id);
  const [notice, setNotice] = useState("");
  const [salePage, setSalePage] = useState(1);
  const params = new URLSearchParams({ page: String(page) });
  if (search) params.set("search", search);
  if (status) params.set("status", status);
  if (scope) params.set("scope", scope);
  if (customer) params.set("customer", customer);
  const receiptQuery = new URLSearchParams({ kind: "SALE", page: String(salePage), search });
  if (customer) receiptQuery.set("customer", customer);
  const sales = useWorklist<{
    results: { id: string; reference: string; at: string; total: string; refunded: boolean }[];
    more: boolean;
  }>(canSeeSales && !status && !scope ? "staff/counter/history/?" + receiptQuery : "", revision);
  const list = useWorklist<PageResult<StaffOrder>>("staff/orders/?" + params, revision);
  const detail = useWorklist<StaffOrder>(selected ? "staff/orders/" + selected + "/" : "", revision);
  useEffect(() => {
    document.getElementById("ops-content")?.focus();
    window.scrollTo(0, 0);
  }, [selected, page]);
  if (selected && detail.data)
    return (
      <OrderDetails
        row={detail.data}
        close={() => select("")}
        changed={() => {
          refresh((value) => value + 1);
          setNotice(local("وضعیت سفارش و سابقه آن ثبت شد."));
        }}
      />
    );
  return (
    <section className="ops-page">
      <header className="ops-heading">
        <div>
          <small>{local("عملیات سفارش")}</small>
          <h1>{local("مدیریت سفارش‌ها")}</h1>
        </div>
        <button className="ops-btn" onClick={() => refresh((value) => value + 1)}>
          <StaffIcon name="refresh" />
          {local("تازه‌سازی")}
        </button>
      </header>
      <nav className="desk-links">
        {[
          ["", t("All orders", "همه سفارش‌ها", "ټول فرمایشونه")],
          ["?scope=online", t("Online orders", "سفارش‌های آنلاین", "آنلاین فرمایشونه")],
          ...(canSeeSales
            ? [["/staff/sales?kind=SALE", t("In-store sales", "فروش حضوری", "حضوري پلور")]]
            : []),
          ["?status=PENDING", t("Pending", "در انتظار", "پاتې")],
          ["?scope=progress", t("In progress", "در جریان", "روان")],
          ["?scope=complete", t("Completed", "تکمیل شده", "بشپړ شوي")],
          ["?scope=cancelled", t("Cancelled", "لغو شده", "لغوه شوي")],
          ["/staff/returns", t("Returns", "برگشت‌ها", "راستنول")],
          ...(access.dispatch ? [["/staff/deliveries", t("Delivery", "تحویل", "سپارل")]] : []),
          ...(access.pharmacy
            ? [
                ["/staff/sale", t("Quick Sale", "فروش حضوری جدید", "چټک پلور")],
                ["/staff/prescriptions", t("Prescriptions", "نسخه‌ها", "نسخې")],
              ]
            : []),
        ].map(([url, title]) => (
          <Link
            key={url}
            className={
              "ops-btn" +
              (url === (initialStatus ? "?status=" + initialStatus : scope ? "?scope=" + scope : "")
                ? " primary"
                : "")
            }
            href={url.startsWith("/") ? url : "/staff/orders" + url}
          >
            {title}
          </Link>
        ))}
      </nav>
      {customer && (
        <p>
          {t("Customer history", "سابقه مشتری", "د پېرودونکي مخینه")} ·{" "}
          <Link className="ops-link" href="/staff/customers">
            {t("Customers", "مشتریان", "پېرودونکي")}
          </Link>
        </p>
      )}
      {scope === "today" && (
        <p>{t("Today’s online orders", "سفارش‌های آنلاین امروز", "د نن آنلاین فرمایشونه")}</p>
      )}
      {notice && <p role="status">{notice}</p>}
      {(list.failed || detail.failed) && (
        <p role="alert">{local("اطلاعات این بخش دریافت نشد. اتصال را بررسی کنید.")}</p>
      )}
      <section className="ops-box">
        <form
          className="ops-filters"
          onSubmit={(event) => {
            event.preventDefault();
            select("");
            setSalePage(1);
            setSearch(String(new FormData(event.currentTarget).get("search") || "").trim());
            setPage(1);
          }}
        >
          <label>
            {local("جستجوی سفارش")}
            <input
              type="search"
              name="search"
              maxLength={100}
              defaultValue={search}
              placeholder={local("شماره سفارش، ایمیل یا تلفن…")}
            />
          </label>
          <label>
            {local("وضعیت سفارش")}
            <select
              value={status}
              onChange={(e) => {
                select("");
                setStatus(e.target.value);
                setPage(1);
              }}
            >
              <option value="">{local("همه وضعیت‌ها")}</option>
              {orderStatuses.map((value) => (
                <option key={value} value={value}>
                  {orderStatusLabel(value, locale)}
                </option>
              ))}
            </select>
          </label>
          <button className="ops-btn primary">{local("جستجو")}</button>
        </form>
        <h2>
          {t("Online orders", "سفارش‌های آنلاین", "آنلاین فرمایشونه")} ·{" "}
          {list.data ? formatNumber(list.data.count, locale) : "…"}
        </h2>
        {list.data?.count === 0 && <p>{local("سفارشی پیدا نشد.")}</p>}
        {list.data?.results.map((row) => (
          <article className="ops-row" key={row.id}>
            <div>
              <h3>
                <bdi>{row.order_number}</bdi> · {row.branch_name}
              </h3>
              <small>
                <bdi>{row.customer_email}</bdi> · <bdi>{row.customer_phone}</bdi>
              </small>
              <small>
                {orderStatusLabel(row.payment_method, locale)} ·{" "}
                {orderStatusLabel(row.payment_status, locale)}
              </small>
            </div>
            <span className="ops-tag">{orderStatusLabel(row.status, locale)}</span>
            <strong>{formatMoney(row.grand_total, locale)}</strong>
            <button
              className="ops-btn"
              onClick={() => {
                select(row.id);
                setNotice("");
              }}
            >
              {local("جزئیات و اقدام")}
            </button>
          </article>
        ))}
        <Pages page={page} result={list.data} change={setPage} />
      </section>
      {sales.data && !status && !scope && (
        <section className="ops-box">
          <h2>{t("In-store sales", "فروش حضوری", "حضوري پلور")}</h2>
          {sales.data.results.map((r) => (
            <Link className="ops-row" key={r.id} href={"/staff/sales?id=" + r.id}>
              <bdi>{r.reference}</bdi>
              <span>{formatDateTime(r.at, locale, { timeZone: "Asia/Kabul" })}</span>
              {r.refunded && <span>{orderStatusLabel("REFUNDED", locale)}</span>}
              <bdi>{formatMoney(r.total, locale)}</bdi>
            </Link>
          ))}
          <div className="desk-links">
            {salePage > 1 && (
              <button className="ops-btn" onClick={() => setSalePage(salePage - 1)}>
                {t("Previous", "قبلی", "مخکینی")}
              </button>
            )}
            {sales.data.more && (
              <button className="ops-btn" onClick={() => setSalePage(salePage + 1)}>
                {t("Next", "بعدی", "بل")}
              </button>
            )}
          </div>
        </section>
      )}
    </section>
  );
}
