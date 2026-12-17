"use client";
import Link from "next/link";
import { useState, type FormEvent } from "react";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { StaffIcon } from "@/components/staff/StaffIcon";
import { useStaffText, useWorklist } from "@/components/staff/worklist";
import { apiFetch } from "@/lib/api";
import { canEnable, editableMethod, type PaymentMethod } from "@/lib/staff-finance";

const methods="staff/payment-methods/";
export default function PaymentMethodsPage() {
  const t=useStaffText();
  const admin=useStaffProfile().role==="ADMIN";
  const [revision,refresh]=useState(0);
  const [message,setMessage]=useState("");
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  const providers=useWorklist<PaymentMethod[]>(admin?methods:"",revision);
  if(!admin) return <p role="alert">{t("Administrator access required.","دسترسی مدیر ضروری است.","د مدیر لاسرسی اړین دی.")}</p>;
  async function update(event:FormEvent<HTMLFormElement>,method:PaymentMethod) {
    event.preventDefault();
    if (busy || !editableMethod(method)) return;
    const values=new FormData(event.currentTarget);
    const enabled=values.has("enabled");
    const reference=String(values.get("merchant_reference")||"").trim();
    const changed=reference!==method.merchant_reference;
    const toggle=enabled!==method.enabled;
    if (!changed && !toggle) return;
    setError("");setMessage("");
    if (enabled && (changed || (!method.enabled && !canEnable(method)))) {
      setError(t("Save the reference while disabled, then complete merchant verification.","ابتدا در حالت غیرفعال شناسه را ذخیره و تأیید فروشنده را تکمیل کنید.","لومړی په غیرفعال حالت کې پېژند ثبت او د سوداګر تایید بشپړ کړئ."));
      return;
    }
    if (!window.confirm(method.name+" · "+t("Save these changes?","تغییرات ذخیره شود؟","بدلونونه ثبت شي؟"))) return;
    setBusy(true);
    try {
      await apiFetch(methods+encodeURIComponent(method.code)+"/",{
        method:"PATCH",body:JSON.stringify({...(toggle && {enabled}),...(changed && {merchant_reference:reference})})
      });
      setMessage(method.name+" · "+t("Saved","ثبت شد","ثبت شو"));
      refresh(value=>value+1);
    } catch {
      setError(t("Update not confirmed. Refresh and verify merchant setup before retrying.","تغییر تأیید نشد. صفحه را تازه و تنظیمات فروشنده را بررسی کنید.","بدلون تایید نه شو. پاڼه تازه او د سوداګر امستنې وګورئ."));
    } finally {setBusy(false);}
  }
  return <section className="ops-page">
    <header className="ops-heading">
      <h1>{t("Payment methods","روش‌های پرداخت","د پیسو ورکولو لارې")}</h1>
      <div className="ops-actions">
        <button className="ops-btn" disabled={busy} onClick={()=>refresh(value=>value+1)}>{t("Refresh","تازه‌سازی","تازه کول")}</button>
        <Link className="ops-btn primary" href="/staff/finance">{t("Transactions & settlements","معاملات و تسویه‌ها","راکړې ورکړې او تصفیې")}</Link>
      </div>
    </header>
    <p>{t("Use only the public merchant reference. Keep keys and passwords outside this portal. Activation requires approval and a verified transaction.",
      "فقط شناسه عمومی فروشنده را وارد کنید. کلید یا رمز را اینجا وارد نکنید. فعال‌سازی نیازمند مجوز و معامله تأیید شده است.",
      "یوازې د سوداګر عام پېژند ولیکئ. کلي او پټنوم دلته مه لیکئ. د فعالولو لپاره اجازه او تایید شوې راکړه ورکړه اړینه ده.")}</p>
    {message && <p role="status">{message}</p>}
    {(error||providers.failed) && <p role="alert">{error||t("Could not load providers.","روش‌های پرداخت دریافت نشد.","لارې ترلاسه نه شوې.")}</p>}
    <div className="ops-grid">{providers.data?.map(method=>
      <form className="ops-box" key={method.code+method.merchant_reference+method.enabled} onSubmit={event=>update(event,method)}>
        <header className="ops-heading"><h2><bdi>{method.name}</bdi></h2>
          <span className={method.available?"ops-tag good":"ops-tag"}>{method.available?t("Available","در دسترس","شته"):t("Unavailable","غیر فعال","نشته")}</span>
        </header>
        <div className="ops-actions"><StaffIcon name="card"/>
          <bdi>{method.currencies.join(" · ")||"—"}</bdi> · {method.configured?t("Configured","تنظیم شده","تنظیم شوی"):t("Setup required","نیازمند تنظیم","امستنې اړینې دي")}
        </div>
        {editableMethod(method) ? <><label>{t("Public merchant reference","شناسه عمومی فروشنده","د سوداګر عام پېژند")}
          <input name="merchant_reference" autoComplete="off" dir="ltr" defaultValue={method.merchant_reference}
            maxLength={48} pattern={"[a-zA-Z0-9._\\-]+"} readOnly={method.enabled}/>
          <small dir="ltr">A–Z · a–z · 0–9 · . _ -</small>
        </label>
        <label className="inline"><input type="checkbox" name="enabled" defaultChecked={method.enabled} disabled={!method.enabled && !canEnable(method)}/>
          {t("Enable checkout","فعال برای پرداخت","د پیسو ورکولو لپاره فعال")}</label>
        <button type="submit" disabled={busy} className="ops-btn">{t("Save","ذخیره","ثبت")}</button></> :
          <small>{t("Managed through deployment settings","از تنظیمات سیستم مدیریت می‌شود","د سیستم له امستنو اداره کېږي")}</small>}
      </form>)}
    </div>
  </section>;
}
