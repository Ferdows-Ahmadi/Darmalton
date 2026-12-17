"use client";

import styles from "@/components/AuthForm.module.css";
import Link from "next/link";
import { FormEvent, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";

export default function ForgotPasswordPage() {
  const {locale,t}=useLocale();
  const text=(en:string,fa:string,ps:string)=>locale==="en"?en:locale==="fa-AF"?fa:ps;
  const [busy,setBusy]=useState(false),[notice,setNotice]=useState("");
  async function submit(e:FormEvent<HTMLFormElement>){
    e.preventDefault();
    if(busy)return;
    const email=String(new FormData(e.currentTarget).get("email")||"");
    setBusy(true);
    try{
      const r=await fetch("/api/backend/auth/email/request",{
        method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({email,mode:"reset"})});
      setNotice(r.ok?text("If an eligible account exists, check its inbox for the recovery link.","اگر حساب واجد شرایط باشد، لینک بازیابی به ایمیل آن فرستاده می‌شود.","که حساب موجود وي، خپل برېښنالیک د بېرته ترلاسه کولو لینک لپاره وګورئ."):
        text("Email is temporarily unavailable. Try again later.","ارسال ایمیل فعلاً در دسترس نیست. بعداً دوباره کوشش کنید.","اوس برېښنالیک نه لېږل کېږي. وروسته بیا هڅه وکړئ."));
    }catch{setNotice(text("Check your connection and try again.","اتصال اینترنت خود را بررسی کنید.","خپل انټرنېټ وګورئ او بیا هڅه وکړئ."));}
    finally{setBusy(false);}
  }
  return <section className="auth-shell"><div className={`ps-flow ${styles.container}`}>
    <header><h1>{t("forgot")}</h1></header>
    <form className={`auth-card ${styles.card}`} onSubmit={submit}>
    <label>{t("email")}<input required type="email" name="email" autoComplete="email" dir="ltr"/></label>
    <button className="primary wide" disabled={busy}>{text("Send recovery link","ارسال لینک بازیابی","د بېرته ترلاسه کولو لینک ولېږئ")}</button>
    {notice && <p role="status">{notice}</p>}</form><Link className={styles.continue} href="/login">{text("Back to sign in","بازگشت به ورود","بېرته ننوتلو ته")}</Link>
  </div></section>;
}
