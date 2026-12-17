"use client";

import { Workload } from "@/components/staff/Workload";
import Link from "next/link";
import { useEffect, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { StaffIcon } from "@/components/staff/StaffIcon";
import { useStaffText, useWorklist } from "@/components/staff/worklist";
import { FinanceSummary } from "@/components/staff/FinanceSummary";
import { formatMoney, formatNumber } from "@/lib/locale";
import { financePath, kabulDate, type FinancialSummary } from "@/lib/staff-finance";
import { dashboardMetricsForRole } from "@/lib/staff-dashboard";
import { orderStatusLabel } from "@/lib/staff-orders";
import type { PageResult } from "@/lib/types";
import { readPreferences } from "@/lib/staff-preferences";

type DashboardOrder = { id: string; order_number: string; status: string; grand_total: string; placed_at: string };
type Activity = { action: string; at: string; reference: string; actor_id: string };
type Metric = ReturnType<typeof dashboardMetricsForRole>[number];

function Queue({metric, revision}: {metric: Metric; revision: number}) {
  const [,label,icon,href,path] = metric;
  const {locale} = useLocale();
  const t = useStaffText();
  const {data,failed} = useWorklist<{count: number}>(path,revision);
  return <Link className="ops-box ops-queue" href={href}>
    <span className="ops-badge"><StaffIcon name={icon} size={21}/></span>
    <span>{t(...label)}</span>
    <strong>{failed ? t("Unavailable","ناموجود","نشته") : data ? formatNumber(data.count,locale) : "…"}</strong>
    <StaffIcon name="right" size={17}/>
  </Link>;
}

export default function StaffDashboard() {
  const user = useStaffProfile();
  const t = useStaffText();
  const { locale } = useLocale();
  const [refresh, setRefresh] = useState(0);
  const [date, setDate] = useState(kabulDate);
  useEffect(() => {
    const {refreshMinutes}=readPreferences();
    if (refreshMinutes==="manual") return;
    const timer = window.setInterval(() => {
      if (!document.hidden) setRefresh(value => value + 1);
    }, Number(refreshMinutes)*60000);
    return () => window.clearInterval(timer);
  }, []);
  const admin = user.role === "ADMIN";
  const clinical = user.can_review_prescriptions === true;
  const recent = useWorklist<PageResult<DashboardOrder>>("staff/orders/?ordering=-placed_at", refresh);
  const duties=useWorklist<{duty:string}[]>(admin?"operations/deliveries/context/":"",refresh);
  const financial=admin&&duties.data?.some(row=>row.duty==="FINANCE");
  const finance = useWorklist<FinancialSummary>(financial ? financePath(date,date) : "", refresh);
  const activity = useWorklist<Activity[]>(financial ? "staff/activity/" : "", refresh);
  const retry = t("Unable to load. Refresh to try again.", "دریافت نشد. صفحه را تازه کنید.", "ترلاسه نه شو. پاڼه تازه کړئ.");
  const queues = dashboardMetricsForRole(user.role, clinical);

  return <section className="ops-page">
    <header className="ops-heading"><div><small>{t("Darmalton", "درملتون", "درملتون")} · {t("Kabul", "کابل", "کابل")}</small>
      <h1>{admin ? t("Business overview","نمای کلی تجارت","د سوداګرۍ لنډیز") : t("Pharmacy overview","نمای کلی دواخانه","د درملتون لنډیز")}</h1></div>
      <div className="ops-actions">
        <button className="ops-btn" onClick={() => setRefresh(value => value + 1)}><StaffIcon name="refresh"/>{t("Refresh","تازه‌سازی","تازه کول")}</button>
        {admin ? <Link className="ops-btn primary" href="/staff/deliveries"><StaffIcon name="truck"/>{t("Manage deliveries","مدیریت تحویل","د سپارلو مدیریت")}</Link> :
          clinical && <Link className="ops-btn primary" href="/staff/medicines?new=true"><StaffIcon name="plus"/>{t("Add medicine","افزودن دوا","درمل زیات کړئ")}</Link>}
      </div>
    </header>
    <Workload revision={refresh}/>
    <div className="ops-queues" aria-live="polite">{queues.map(metric => <Queue key={metric[0]} metric={metric} revision={refresh}/>)}</div>
    {financial && <section className="ops-box">
      <header className="ops-heading"><h2>{t("Daily finances", "امور مالی روزانه", "ورځنۍ مالي چارې")}</h2>
        <input aria-label={t("Kabul date","تاریخ کابل","د کابل نېټه")} type="date" value={date} onChange={e => setDate(e.target.value || kabulDate())}/></header>
      {finance.data ? <FinanceSummary data={finance.data} compact/> : <p>{finance.failed ? retry : "…"}</p>}
    </section>}
    <div className="ops-columns">
      <article className="ops-box">
        <header className="ops-heading"><h2>{t("Recent orders","سفارش‌های تازه","وروستي فرمایشونه")}</h2>
          <Link className="ops-link" href="/staff/orders">{t("All orders","همه سفارش‌ها","ټول فرمایشونه")}</Link></header>
        {!recent.data ? <p>{recent.failed ? retry : "…"}</p> : recent.data.count === 0 ?
          <p>{t("No orders yet.","هنوز سفارشی ثبت نشده.","لا فرمایش نشته.")}</p> :
          <div className="ops-list">{recent.data.results.slice(0,6).map(order =>
            <Link className="ops-row" key={order.id} href={"/staff/orders?search="+encodeURIComponent(order.order_number)}>
              <div><bdi>{order.order_number}</bdi><small>{new Date(order.placed_at).toLocaleString(locale,{timeZone:"Asia/Kabul", dateStyle:"short",timeStyle:"short"})}</small></div>
              <span className="ops-tag">{orderStatusLabel(order.status,locale)}</span>
              <strong><bdi>{formatMoney(order.grand_total,locale)}</bdi></strong>
            </Link>)}</div>}
      </article>
      {financial ? <article className="ops-box"><h2>{t("Recent activity & approvals","فعالیت و تأییدهای اخیر","وروستي فعالیتونه او تاییدونه")}</h2>
        {!activity.data ? <p>{activity.failed ? retry : "…"}</p> : activity.data.length === 0 ?
          <p>{t("No recent activity","فعالیت تازه‌ای نیست","نوی فعالیت نشته")}</p> :
          <ol className="ops-feed">{activity.data.slice(0,8).map((event,index) => <li key={index}>
            <bdi>{event.action.replaceAll("_"," ")}</bdi>
            <small>{new Date(event.at).toLocaleString(locale,{timeZone:"Asia/Kabul", dateStyle:"short",timeStyle:"short"})}</small>
          </li>)}</ol>}
      </article> : <article className="ops-box"><h2>{t("Daily tasks","کارهای روزانه","ورځنۍ چارې")}</h2>
        {clinical && <>
          <Link className="ops-row" href="/staff/medicines"><StaffIcon name="medicine"/>{t("Receive stock","افزودن موجودی","زېرمه زیاته کړئ")}</Link>
          <Link className="ops-row" href="/staff/products?new=true"><StaffIcon name="plus"/>{t("Add another product","افزودن محصول دیگر","نور توکي زیات کړئ")}</Link>
          <Link className="ops-row" href="/staff/prescriptions?status=UNDER_REVIEW"><StaffIcon name="rx"/>{t("Continue reviews","ادامه بررسی نسخه‌ها","د نسخو کتنې ته دوام ورکړئ")}</Link>
        </>}
        <Link className="ops-row" href="/staff/orders?status=CONFIRMED"><StaffIcon name="orders"/>{t("Prepare orders","آماده‌سازی سفارش‌ها","فرمایشونه چمتو کړئ")}</Link>
      </article>}
    </div>
  </section>;
}
