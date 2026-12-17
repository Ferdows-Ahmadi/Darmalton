"use client";

import { useState, type FormEvent } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { apiFetch } from "@/lib/api";

type Enrollment = { secret?: string; recovery_codes?: string[] };

export function StaffEnrollment() {
  const { locale, t } = useLocale();
  const text = (en: string, fa: string, ps: string) => locale === "en" ? en : locale === "ps-AF" ? ps : fa;
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(false);
  const [setup, setSetup] = useState<Enrollment>({});

  function close() {
    setOpen(false);
    setError(false);
    setSetup({});
  }

  async function enroll(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = event.currentTarget;
    setBusy(true);
    setError(false);
    try {
      const result = await apiFetch<Enrollment>("auth/staff/enroll/", {
        method: "POST", body: JSON.stringify(Object.fromEntries(new FormData(form)))
      });
      if (!result.secret && !result.recovery_codes?.length) throw new Error();
      if (result.recovery_codes) form.reset();
      setSetup(result);
    } catch {
      setError(true);
    } finally {
      setBusy(false);
    }
  }

  if (!open) return (
    <button type="button" className="staff-secondary-action" onClick={() => setOpen(true)}>
      {text("Set up an authenticator", "فعال‌کردن برنامهٔ تأیید", "د تاییدوونکي اپ فعالول")}
    </button>
  );
  return (
    <form className="auth-card" onSubmit={enroll} autoComplete="off" method="post">
      <h2>{text("Staff verification", "تأیید هویت کارمندان", "د کارکوونکو تایید")}</h2>
      {setup.recovery_codes ? <>
        <p role="status">{text(
          "Save these one-use recovery codes securely. They are shown once. Use a new authenticator code when signing in.",
          "این کدهای یک‌بارمصرف بازیابی را در جای امن نگه دارید. فقط یک بار نمایش داده می‌شوند. هنگام ورود کد تازه‌ را وارد کنید.",
          "دا یوځلي کوډونه خوندي وساتئ. یوازې یو ځل ښکاري. د ننوتلو لپاره نوی کوډ وکاروئ."
        )}</p>
        <ul dir="ltr">{setup.recovery_codes.map(code => <li key={code}><code>{code}</code></li>)}</ul>
      </> : <>
        <label>{t("email")}<input type="email" name="email" dir="ltr" required readOnly={!!setup.secret} /></label>
        <label>{t("password")}<input type="password" name="password" dir="ltr" autoComplete="current-password" required readOnly={!!setup.secret} /></label>
        <label>{text("Invitation from your administrator", "کد دعوت مسئول سیستم", "د سیسټم د مسؤل بلنلیک")}
          <input type="password" dir="ltr" name="ticket" required readOnly={!!setup.secret} maxLength={128} />
        </label>
        {setup.secret && <>
          <p>{text("Enter this setup key in your authenticator.", "این کلید را در برنامهٔ تأیید وارد کنید.", "دا کیلي په تاییدوونکي اپ کې ولیکئ.")}</p>
          <code dir="ltr" style={{ overflowWrap: "anywhere" }}>{setup.secret}</code>
          <label>{text("Six-digit code", "کد شش‌رقمی", "شپږ عددي کوډ")}
            <input dir="ltr" required name="code" autoComplete="one-time-code" inputMode="numeric" pattern="[0-9]{6}" />
          </label>
        </>}
        {error && <p role="alert" className="form-error">{text(
          "Check your invitation, account details and code, then try again.",
          "کد دعوت، معلومات حساب و کد تأیید را بررسی کنید و دوباره کوشش کنید.",
          "بلنلیک، د حساب معلومات او کوډ وګورئ او بیا هڅه وکړئ."
        )}</p>}
        <button className="primary wide" disabled={busy}>{setup.secret
          ? text("Confirm", "تأیید", "تایید")
          : text("Get setup key", "گرفتن کلید", "کیلي ترلاسه کړئ")}</button>
      </>}
      <button type="button" onClick={close} disabled={busy}>{text("Back to sign in", "بازگشت به ورود", "بېرته ننوتلو ته")}</button>
    </form>
  );
}
