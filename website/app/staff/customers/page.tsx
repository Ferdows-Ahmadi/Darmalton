"use client";
import Link from "next/link";
import { useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { Pages, useStaffText, useWorklist } from "@/components/staff/worklist";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { formatDateTime, formatNumber, formatMoney } from "@/lib/locale";
import { orderStatusLabel } from "@/lib/staff-orders";
import type { User, Order, PageResult } from "@/lib/types";

type Customer = User & {
  order_count: number;
  last_order: string | null;
  is_active: boolean;
  total_spent?: string;
};
export default function Customers() {
  const t = useStaffText(),
    { locale } = useLocale(),
    user = useStaffProfile();
  const [search, find] = useState(""),
    [selected, select] = useState(""),
    [page, change] = useState(1);
  const list = useWorklist<PageResult<Customer>>(
    "auth/staff/customers/?" + new URLSearchParams({ page: String(page), search }),
    0,
  );
  const history = useWorklist<PageResult<Order>>(selected ? "staff/orders/?customer=" + selected : "", 0);
  const date = (at: string) => formatDateTime(at, locale, { timeZone: "Asia/Kabul" });
  const support = t("Customer support", "پشتیبانی مشتریان", "د پېرودونکو ملاتړ");
  return (
    <section className="ops-page">
      <header className="ops-heading">
        <h1>{t("Customers", "مشتریان", "پېرودونکي")}</h1>
        {user.can_review_prescriptions && (
          <Link className="ops-btn" href="/staff/support">
            {support}
          </Link>
        )}
      </header>
      <form
        className="ops-filters"
        onSubmit={(e) => {
          e.preventDefault();
          find(String(new FormData(e.currentTarget).get("query") || "").trim());
          select("");
          change(1);
        }}
      >
        <label>
          {t("Name, phone or email", "نام، تلفن یا ایمیل", "نوم، ټیلیفون یا برېښنالیک")}
          <input type="search" name="query" maxLength={100} />
        </label>
        <button className="ops-btn primary">{t("Search", "جستجو", "لټون")}</button>
      </form>
      {(list.failed || history.failed) && (
        <p role="alert">
          {t("Unable to load. Please try again.", "دریافت نشد، دوباره کوشش کنید.", "بیا هڅه وکړئ.")}
        </p>
      )}
      <section className="ops-box">
        {list.data?.count === 0 && (
          <p>{t("No customers found", "مشتری پیدا نشد", "پېرودونکی ونه موندل شو")}</p>
        )}
        {list.data?.results.map((c) => (
          <article key={c.id}>
            <div className="ops-row">
              <div>
                <h3>
                  <bdi>{[c.first_name, c.last_name].join(" ").trim() || c.email}</bdi>
                </h3>
                <bdi dir="ltr">{c.phone || "—"}</bdi> ·{" "}
                {c.is_active ? t("Active", "فعال", "فعال") : t("Inactive", "غیرفعال", "غیرفعال")}
              </div>
              <div>
                {t("Orders", "سفارش‌ها", "فرمایشونه")} · {formatNumber(c.order_count, locale)}
                <small>
                  {t("Last order", "آخرین سفارش", "وروستی فرمایش")} ·{" "}
                  {c.last_order ? date(c.last_order) : "—"}
                </small>
              </div>
              {c.total_spent != null && (
                <div>
                  {t("Paid at your branches", "پرداخت در شعبه‌های شما", "ستاسو څانګو ته ورکړې")}
                  <strong>{formatMoney(c.total_spent, locale)}</strong>
                </div>
              )}
              <button
                className="ops-btn"
                aria-expanded={selected === c.id}
                onClick={() => select(selected === c.id ? "" : c.id)}
              >
                {t("Details", "جزئیات", "جزییات")}
              </button>
            </div>
            {selected === c.id && (
              <section className="ops-box">
                <bdi>{c.email}</bdi>
                <div className="desk-links">
                  <Link className="ops-btn" href={"/staff/orders?customer=" + c.id}>
                    {t("Order history", "سابقه سفارش‌ها", "د فرمایشونو مخینه")}
                  </Link>
                  {user.can_review_prescriptions && (
                    <Link className="ops-btn" href={"/staff/support?customer=" + c.id}>
                      {support}
                    </Link>
                  )}
                </div>
                {history.data?.results.slice(0, 5).map((o) => (
                  <Link className="desk-line" key={o.id} href={"/staff/orders?id=" + o.id}>
                    <bdi>{o.order_number}</bdi>{" "}
                    <span>
                      {orderStatusLabel(o.status, locale)} · {date(o.placed_at)}
                    </span>
                  </Link>
                ))}
              </section>
            )}
          </article>
        ))}
        <Pages
          page={page}
          result={list.data}
          change={(n) => {
            change(n);
            select("");
          }}
        />
      </section>
    </section>
  );
}
