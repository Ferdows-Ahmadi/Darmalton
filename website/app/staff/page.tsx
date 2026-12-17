"use client";
import Link from "next/link";
import { useEffect, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { StaffIcon } from "@/components/staff/StaffIcon";
import { useStaffText, useWorklist } from "@/components/staff/worklist";
import { formatMoney, formatNumber,formatDateTime } from "@/lib/locale";
import { orderStatusLabel } from "@/lib/staff-orders";
import { readPreferences } from "@/lib/staff-preferences";
import type { FinancialSummary } from "@/lib/staff-finance";

type StockItem={id:string;name:string;available:number;expiry:string|null};
type Daily={
  today:string;online:number;pending:number;
  stock?:{total:number;review:number;available:number;low:number;out:number;incomplete:number;expired:number;expiring:number;
      stock_visible:boolean;expiring_items:StockItem[];low_items:StockItem[]};
  recent:{id:string;order_number:string;placed_at:string;status:string}[];
  finance?:Pick<FinancialSummary,"transactions">&{sales:string;purchases:string|null};
};
export default function StaffDashboard(){
  const {access:a}=useStaffProfile();
  const {locale}=useLocale();
  const t=useStaffText();
  const [tick,refresh]=useState(0);
  const {data:d,failed}=useWorklist<Daily>("staff/today/",tick);
  useEffect(()=>{
    const {refreshMinutes}=readPreferences();
    const update=()=>{if(!document.hidden)refresh(n=>n+1)};
    const timer=refreshMinutes==="manual"?undefined:window.setInterval(update,+refreshMinutes*60000);
    window.addEventListener("online",update);
    return ()=>{clearInterval(timer);window.removeEventListener("online",update)};
  },[]);
  const stock=d?.stock;
  const num=(n:number)=>formatNumber(n,locale);
  const none=t("Nothing to show","موردی نیست","څه نشته");
  const stamp=(s:string)=>formatDateTime(s,locale,{timeZone:"Asia/Kabul"});
  const action=(href:string,icon:string,title:string)=> <Link href={"/staff/"+href} className="desk-action">
      <StaffIcon name={icon} size={23}/>{title}<StaffIcon name="right" size={17}/></Link>;
  const measure=(url:string,label:string,value:string|number,kind="")=>
    <Link href={"/staff/"+url} className={"desk-metric "+kind}><span>{label}</span><strong>{typeof value==="number"?num(value):value}</strong></Link>;
  const items=(label:string,filter:string,rows:StockItem[])=><section className="ops-box">
    <h2><Link href={"/staff/inventory?filter="+filter}>{label}</Link></h2>
    {!rows.length&&<small>{none}</small>}
    {rows.map(r=><Link className="desk-line" href={"/staff/medicines?product="+encodeURIComponent(r.id)} key={r.id}><bdi>{r.name}</bdi>
      <bdi>{filter==="low"?num(r.available):r.expiry}</bdi></Link>)}</section>;
  return <main className="ops-page desk-overview">
    <header className="ops-heading">
      <div><h1>{t("Overview","نمای کلی","لنډیز")}</h1>
        <small>{t("Today in Kabul","امروز در کابل","نن په کابل کې")} · <bdi>{locale==="ps-AF"?formatDateTime(new Date().toISOString(),locale,{timeZone:"Asia/Kabul"}).split(",")[0]:new Intl.DateTimeFormat(locale,{timeZone:"Asia/Kabul",weekday:"long",day:"numeric",month:"long"}).format(new Date())}</bdi></small>
      </div>
      <button className="ops-btn" onClick={()=>refresh(n=>n+1)}><StaffIcon name="refresh" size={16}/>{t("Refresh","تازه‌سازی","تازه کول")}</button>
    </header>
    <div className="desk-actions">
      {a.products&&action("medicines?add=1","plus",t("Add Medicine","افزودن دوا","درمل زیاتول"))}
      {a.pharmacy&&action("purchase","inventory",t("Record Purchase","ثبت خرید","پېر ثبتول"))}
      {a.pharmacy&&action("sale","cart",t("Quick Sale","فروش حضوری","حضوري پلور"))}
      {action("orders","orders",t("Orders","سفارش‌ها","فرمایشونه"))}
    </div>
    {a.manager&&(!a.pharmacy||!a.finance)&&<div className="desk-guide"><StaffIcon name="shield"/>
      <span>{t("Assign a branch pharmacist for stock and sales, and a finance administrator for reports.","برای خرید و فروش، فارمسست شعبه و برای گزارش‌ها، مدیر مالی تعیین کنید.","د پېر او پلور لپاره درمل جوړونکی او د راپورونو لپاره مالي مدیر وټاکئ.")}</span>
      <Link className="ops-link" href="/staff/users?access=1">{t("Staff access","صلاحیت کارمندان","د کارکوونکو لاسرسی")}</Link></div>}
    {failed?<p role="alert">{t("Unable to load. Try refreshing.","دریافت نشد. تازه‌سازی کنید.","ترلاسه نه شو. بیا هڅه وکړئ.")}</p>:!d?<p role="status">…</p>:<>
    <div className="desk-metrics">
      {stock&&measure("medicines",t("All products","همه دواها و محصولات","ټول توکي"),stock.total)}
      {stock?.stock_visible&&<>
        {measure("inventory?filter=available",t("In stock","موجود","شته"),stock.available,"ok")}
        {measure("inventory?filter=out",t("Out of stock","ناموجود","نشته"),stock.out,"bad")}
        {measure("inventory?filter=low",t("Low stock","موجودی کم","لږه زېرمه"),stock.low,"warn")}
        {measure("inventory?filter=expiring",t("Expiring soon","نزدیک انقضا","پای ته نږدې"),stock.expiring,"warn")}
        {measure("inventory?filter=expired",t("Expired","منقضی","پای ته رسېدلي"),stock.expired,"bad")}
      </>}
      {stock&&measure("medicines?filter=incomplete",t("Needs information","معلومات ناقص","نیمګړي معلومات"),stock.incomplete)}
      {stock&&measure("medicines?filter=review",t("Pending product checks","دواهای منتظر بررسی","د توکو کتنه پاتې ده"),stock.review)}
      {measure("orders?scope=today",t("Online orders today","سفارش‌های آنلاین امروز","د نن آنلاین فرمایشونه"),d.online)}
      {measure("orders?status=PENDING",t("Pending orders","سفارش‌های در انتظار","پاتې فرمایشونه"),d.pending,"warn")}
      {d.finance&&<>
        {measure("finance",t("Sales today","فروش امروز","د نن پلور"),formatMoney(d.finance.sales,locale))}
        {measure("sales?kind=PURCHASE&start="+d.today+"&end="+d.today,t("Purchases today","خرید امروز","د نن پېر"),d.finance.purchases===null?"—":formatMoney(d.finance.purchases,locale))}
      </>}
    </div>
    <div className="desk-columns">
      <section className="ops-box"><h2><Link href="/staff/orders">{t("Recent orders","سفارش‌های اخیر","وروستي فرمایشونه")}</Link></h2>
        {!d.recent.length&&<small>{none}</small>}
        {d.recent.map(r=><Link key={r.id} className="desk-line" href={"/staff/orders?id="+r.id}><span><bdi>{r.order_number}</bdi><small>{stamp(r.placed_at)}</small></span>
          <span className="ops-tag">{orderStatusLabel(r.status,locale)}</span></Link>)}
      </section>
      {d.finance&&<section className="ops-box"><h2><Link href="/staff/finance">{t("Recent transactions","معامله‌های اخیر","وروستۍ راکړې ورکړې")}</Link></h2>
        {!d.finance.transactions.length&&<small>{none}</small>}
        {d.finance.transactions.map((r,i)=><div key={i} className="desk-line"><span>{orderStatusLabel(r.status,locale)}<small><bdi>{r.order_number}</bdi></small></span>
          <bdi>{r.amount===null?"—":formatMoney(r.amount,locale)}</bdi></div>)}</section>}
      {stock?.stock_visible&&<>
        {items(t("Expiring soon","دواهای نزدیک انقضا","پای ته نږدې درمل"),"expiring",stock.expiring_items)}
        {items(t("Low stock","دواهای کم‌موجود","لږ پاتې درمل"),"low",stock.low_items)}
      </>}
    </div>
    </>}
  </main>
}
