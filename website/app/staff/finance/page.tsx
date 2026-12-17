"use client";
import Link from "next/link";
import { useState, type FormEvent } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { FinanceSummary } from "@/components/staff/FinanceSummary";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { useStaffText, useWorklist, useWorklistActions } from "@/components/staff/worklist";
import { formatDateTime, formatMoney } from "@/lib/locale";
import {
  financeDates,
  financePath,
  kabulDate,
  previousKabulDay,
  type FinancialSummary,
} from "@/lib/staff-finance";
import { backendProxyPath } from "@/lib/api";
import { orderStatusLabel } from "@/lib/staff-orders";

type Duty = { branch_id: string; branch_name: string; duty: string };
export default function FinancePage() {
  const t = useStaffText();
  const { role } = useStaffProfile();
  if (role !== "ADMIN")
    return (
      <p role="alert">
        {t("Administrator access required.", "دسترسی مدیر ضروری است.", "د مدیر لاسرسی اړین دی.")}
      </p>
    );
  return <Finance />;
}

function Finance() {
  const t = useStaffText();
  const { locale } = useLocale();
  const { access } = useStaffProfile();
  const labels = [
    t("Today", "امروز", "نن"),
    t("Yesterday", "دیروز", "پرون"),
    t("Last 7 days", "هفت روز اخیر", "تېرې ۷ ورځې"),
    t("This month", "این ماه", "دا میاشت"),
    t("Previous month", "ماه گذشته", "تېره میاشت"),
  ];
  const [period, setPeriod] = useState(() => ({ from: kabulDate(), to: kabulDate() }));
  const [editing, setEditing] = useState(false);
  const [closing, setClosing] = useState(false);
  const actions = useWorklistActions();
  const membership = useWorklist<Duty[]>("operations/deliveries/context/", actions.revision);
  const branches = membership.data?.filter((item) => item.duty === "FINANCE") || [];
  const report = useWorklist<FinancialSummary>(
    branches.length ? financePath(period.from, period.to) : "",
    actions.revision,
  );
  if (!membership.data && !membership.failed) return <p role="status">…</p>;
  if (!branches.length)
    return (
      <section className="ops-box">
        <p>
          {t(
            "A finance assignment is required to view branch reports.",
            "برای گزارش شعبه مسئولیت مالی لازم است.",
            "د څانګې د راپورونو لپاره مالي دنده اړینه ده.",
          )}
        </p>
        <Link className="ops-btn" href="/staff/users">
          {t("Staff duties", "وظایف کارمندان", "د کارکوونکو دندې")}
        </Link>
      </section>
    );
  const expense = t("Record expense", "ثبت مصرف", "لګښت ثبت کړئ");
  const close = t("Confirm daily expenses", "تأیید مصارف روزانه", "ورځني لګښتونه تایید کړئ");
  async function record(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const day = String(form.get("day"));
    const saved = await actions.submit(
      closing ? "staff/finance/close/" : "staff/finance/",
      Object.fromEntries(form),
    );
    if (saved) {
      setEditing(false);
      setPeriod({ from: day, to: day });
    }
  }
  return (
    <section className="ops-page">
      <header className="ops-heading">
        <div>
          <small>{t("Kabul time", "وقت کابل", "د کابل وخت")} · AFN</small>
          <h1>{t("Finance & Reports", "امور مالی و گزارش‌ها", "مالي چارې او راپورونه")}</h1>
        </div>
        <div className="ops-actions">
          {report.data && (
            <>
              <a
                className="ops-btn"
                href={backendProxyPath(financePath(period.from, period.to) + "&export=xlsx")}
                download
              >
                Excel
              </a>
              <button className="ops-btn" type="button" onClick={() => window.print()}>
                {t("Print / Save PDF", "چاپ / ذخیره PDF", "چاپ / PDF خوندي کړئ")}
              </button>
            </>
          )}
          <Link className="ops-btn" href="/staff/deliveries">
            {t("Reconcile cash", "تسویه نقدی", "نغدې تصفیه کړئ")}
          </Link>
          <Link className="ops-btn" href="/staff/promotions">
            {t("Discounts", "تخفیف‌ها", "تخفیفونه")}
          </Link>
          {access.payments && (
            <Link className="ops-btn" href="/staff/payment-methods">
              {t("Payment methods", "روش‌های پرداخت", "د پیسو ورکولو لارې")}
            </Link>
          )}
          {!!branches.length && (
            <>
              <button
                className="ops-btn"
                disabled={actions.busy}
                aria-expanded={editing && closing}
                onClick={() => {
                  setClosing(true);
                  setEditing(!editing || !closing);
                }}
              >
                {close}
              </button>
              <button
                className="ops-btn primary"
                disabled={actions.busy}
                aria-expanded={editing && !closing}
                onClick={() => {
                  setClosing(false);
                  setEditing(!editing || closing);
                }}
              >
                {expense}
              </button>
            </>
          )}
        </div>
      </header>
      {actions.message && <p role="status">{actions.message}</p>}
      {editing && !!branches.length && (
        <form className="ops-box" key={String(closing)} onSubmit={record}>
          <h2>{closing ? close : expense}</h2>
          <div className="ops-fields">
            <label>
              {t("Branch", "شعبه", "څانګه")}
              <select name="branch_id" required>
                {branches.map((branch) => (
                  <option key={branch.branch_id} value={branch.branch_id}>
                    {branch.branch_name}
                  </option>
                ))}
              </select>
            </label>
            <label>
              {t("Kabul date", "تاریخ کابل", "د کابل نېټه")}
              <input
                name="day"
                type="date"
                required
                max={closing ? previousKabulDay() : kabulDate()}
                defaultValue={closing ? previousKabulDay() : kabulDate()}
              />
            </label>
            {closing ? (
              <label className="inline wide">
                <input type="checkbox" required />
                {t(
                  "I checked all expenses for this branch and completed day. Later expenses require reconfirmation.",
                  "ثبت کامل مصارف این شعبه را برای روز گذشتهٔ انتخاب‌شده تأیید می‌کنم. ثبت مصارف بعدی نیازمند تأیید مجدد است.",
                  "د دې څانګې د ټاکلې تېرې ورځې ټول لګښتونه مې وکتل. نوي لګښتونه بیا تایید غواړي.",
                )}
              </label>
            ) : (
              <>
                <label>
                  {t("Amount", "مبلغ", "مقدار")} · AFN
                  <input name="amount" type="number" min="0.01" max="999999999999.99" step="0.01" required />
                </label>
                <label>
                  {t("Unique receipt reference", "شماره یکتای رسید", "د رسید ځانګړې شمېره")}
                  <input name="reference" dir="ltr" maxLength={96} pattern={"[a-zA-Z0-9._\\-]+"} required />
                  <small dir="ltr">A–Z · a–z · 0–9 · . _ -</small>
                </label>
                <label className="wide">
                  {t("Description", "توضیحات", "تشریح")}
                  <input name="description" maxLength={160} required />
                </label>
              </>
            )}
          </div>
          <div className="ops-actions">
            <button className="ops-btn primary" disabled={actions.busy}>
              {closing ? close : expense}
            </button>
            <button
              type="button"
              className="ops-btn"
              disabled={actions.busy}
              onClick={() => setEditing(false)}
            >
              {t("Cancel", "انصراف", "لغوه کول")}
            </button>
          </div>
        </form>
      )}
      <section className="ops-box">
        <div className="desk-links">
          {financeDates().map((range, i) => (
            <button
              className={"ops-btn" + (range.from === period.from && range.to === period.to ? " primary" : "")}
              key={i}
              onClick={() => setPeriod(range)}
            >
              {labels[i]}
            </button>
          ))}
        </div>
        <form
          className="ops-filters"
          key={period.from + period.to}
          onSubmit={(event) => {
            event.preventDefault();
            const values = new FormData(event.currentTarget);
            const from = String(values.get("from")),
              to = String(values.get("to"));
            setPeriod({ from, to });
            actions.refresh();
          }}
        >
          <label>
            {t("From", "از تاریخ", "له نېټې")}
            <input name="from" type="date" defaultValue={period.from} required />
          </label>
          <label>
            {t("To", "تا تاریخ", "تر نېټې")}
            <input name="to" type="date" defaultValue={period.to} required />
          </label>
          <button className="ops-btn">{t("Apply dates", "تطبیق تاریخ", "نېټې وکاروئ")}</button>
        </form>
        <h2>
          <bdi>{period.from}</bdi> – <bdi>{period.to}</bdi>
        </h2>
        {report.failed || membership.failed ? (
          <p role="alert">
            {t(
              "Check dates and branch finance access, then retry.",
              "تاریخ‌ها و صلاحیت مالی شعبه را بررسی کنید.",
              "نېټې او د څانګې مالي لاسرسی وګورئ.",
            )}
          </p>
        ) : report.data ? (
          <FinanceSummary data={report.data} />
        ) : (
          "…"
        )}
        <small>
          {t(
            "Net profit requires verified costs and expense confirmation for each branch and day.",
            "سود خالص نیازمند قیمت خرید معتبر و تأیید مصارف هر شعبه برای هر روز است.",
            "خالصه ګټه د هرې څانګې او ورځې لپاره تایید شوې بیې او تایید شوي لګښتونه غواړي.",
          )}
        </small>
      </section>
      <div className="desk-links">
        {[
          ["SALE", t("Sales history", "سابقه فروش", "د پلور مخینه")],
          ["PURCHASE", t("Purchase history", "سابقه خرید", "د پېر مخینه")],
          ["REFUND", t("Refund history", "سابقه بازپرداخت", "د بېرته تادیې مخینه")],
        ].map(([kind, title]) => (
          <Link
            key={kind}
            className="ops-btn"
            href={"/staff/sales?kind=" + kind + "&start=" + period.from + "&end=" + period.to}
          >
            {title}
          </Link>
        ))}
        <Link className="ops-btn" href="/staff/sales?offers=1">
          {t("In-store discounts", "تخفیف‌های فروش حضوری", "د حضوري پلور تخفیف")}
        </Link>
        <Link className="ops-btn" href="/staff/returns">
          {t("Online returns", "برگشت سفارش آنلاین", "د آنلاین فرمایش ستنول")}
        </Link>
      </div>
      {!!report.data?.performance?.length && (
        <section className="ops-box">
          <h2>{t("Top products by sales", "محصولات پرفروش", "ډېر پلورل شوي توکي")}</h2>
          {report.data.performance.slice(0, 10).map((r, i) => (
            <div key={i} className="ops-row">
              <bdi>{r.name}</bdi>
              <span>
                {r.units.toLocaleString(locale)} {t("units", "واحد", "واحده")}
              </span>
              <bdi>{formatMoney(r.sales, locale)}</bdi>
            </div>
          ))}
        </section>
      )}
      <section className="ops-box">
        <h2>{t("Latest 100 transactions", "آخرین ۱۰۰ معامله", "وروستۍ ۱۰۰ راکړې ورکړې")}</h2>
        {report.data?.transactions.length === 0 && (
          <p>
            {t(
              "No entries for these dates.",
              "در این تاریخ‌ها معامله‌ای ثبت نشده.",
              "په دې نېټو کې ریکارډ نشته.",
            )}
          </p>
        )}
        {report.data?.transactions.map((row, i) => (
          <div className="ops-row" key={i}>
            <div>
              <bdi>{row.order_number || "—"}</bdi> · <bdi>{orderStatusLabel(row.method, locale)}</bdi>
              <small>{formatDateTime(row.at, locale, { timeZone: "Asia/Kabul" })}</small>
            </div>
            <span className="ops-tag">{orderStatusLabel(row.status, locale)}</span>
            <bdi>{row.amount === null ? "—" : formatMoney(row.amount, locale)}</bdi>
          </div>
        ))}
      </section>
    </section>
  );
}
