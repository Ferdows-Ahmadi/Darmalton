"use client";

import { StoreSettings, AndroidDownloads } from "@/components/staff/StoreSettings";
import Link from "next/link";
import { useEffect, useState } from "react";
import { useStaffText } from "@/components/staff/worklist";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { readPreferences, savePreferences } from "@/lib/staff-preferences";

export default function StaffSettingsPage() {
  const t=useStaffText();
  const user=useStaffProfile();
  const [preferences,setPreferences]=useState({compactTables:false, reduceMotion:false, refreshMinutes:"5"});
  const [saved,setSaved]=useState<boolean>();
  useEffect(()=>setPreferences(readPreferences()),[]);
  return <section className="ops-page">
    <header className="ops-heading"><h1>{t("Settings","تنظیمات","امستنې")}</h1></header>
    {user.role==="ADMIN" && <section className="ops-box">
      <h2>{t("Business settings","تنظیمات کاری","د سوداګرۍ امستنې")}</h2>
      <div className="ops-actions">
        {user.access.payments&&<Link href="/staff/payment-methods" className="ops-btn">{t("Payment methods","روش‌های پرداخت","د پیسو ورکولو لارې")}</Link>}
        {user.access.manager&&<Link href="/staff/users" className="ops-btn">{t("Accounts & roles","حساب‌ها و نقش‌ها","حسابونه او رولونه")}</Link>}
        <Link href="/staff/cms" className="ops-btn">{t("Storefront content","محتوای فروشگاه","د پلورنځي منځپانګه")}</Link>
        {user.access.finance&&<Link href="/staff/promotions" className="ops-btn">{t("Discounts","تخفیف‌ها","تخفیفونه")}</Link>}
        <Link href="/staff/inventory" className="ops-btn">{t("Check stock and expiry","بررسی موجودی و تاریخ انقضا","زېرمه او د پای نېټه وګورئ")}</Link>
      </div>
    </section>}
    {user.role==="ADMIN" && <StoreSettings/>}
    <AndroidDownloads admin={user.role==="ADMIN"}/>
    <form className="ops-box" onChange={()=>setSaved(undefined)} onSubmit={event=>{
      event.preventDefault();
      setSaved(savePreferences(preferences));
    }}>
      <h2>{t("On this device","در این دستگاه","په دې وسیله")}</h2>
      <label className="inline"><input type="checkbox" checked={preferences.compactTables}
        onChange={e=>setPreferences({...preferences,compactTables:e.target.checked})}/>
        {t("Compact tables","جدول‌های فشرده","لنډ جدولونه")}</label>
      <label className="inline"><input type="checkbox" checked={preferences.reduceMotion}
        onChange={e=>setPreferences({...preferences,reduceMotion:e.target.checked})}/>
        {t("Reduce motion","کاهش حرکت","خوځښت کم کړئ")}</label>
      <label>{t("Overview refresh interval","فاصله تازه‌سازی نمای کلی","د لنډیز د تازه کولو وخت")}
        <select value={preferences.refreshMinutes} onChange={e=>setPreferences({...preferences,refreshMinutes:e.target.value})}>
          {["2","5","10"].map(n=><option key={n} value={n}>{n} {t("minutes","دقیقه","دقیقې")}</option>)}
          <option value="manual">{t("Manual only","فقط دستی","یوازې په لاس")}</option>
        </select>
      </label>
      <div className="ops-actions"><button className="ops-btn primary">{t("Save","ذخیره","ثبت")}</button>
        {saved===true && <span role="status">{t("Saved","ثبت شد","ثبت شو")}</span>}
        {saved===false && <span role="alert">{t("Device storage unavailable","حافظه دستگاه در دسترس نیست","د وسیلې زېرمه نشته")}</span>}
      </div>
    </form>
  </section>;
}
