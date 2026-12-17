"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { apiFetch, ApiError } from "@/lib/api";
import { useStaffText } from "./worklist";
import style from "./StaffAccess.module.css";

type Activation = {
  secret?: string;
  existing?: boolean;
  confirmation?: string;
  recovery_codes?: string[];
  activated?: boolean;
};

export function StaffActivation() {
  const t = useStaffText();
  const { t: label } = useLocale();
  const [open, setOpen] = useState(false);
  const [invite, setInvite] = useState("");
  const [setup, setSetup] = useState<Activation>({});
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);
  const heading = useRef<HTMLHeadingElement>(null);
  const action = t("Activate or recover access", "فعال‌سازی یا بازیابی دسترسی", "لاسرسی فعال یا بېرته ترلاسه کړئ");

  useEffect(() => {
    // The fragment never enters an HTTP request. Do not retain it in history.
    const code = new URLSearchParams(window.location.hash.substring(1)).get("activate");
    if (code === null) return;
    window.history.replaceState(window.history.state, "", window.location.pathname + window.location.search);
    if (/^[a-zA-Z0-9_-]{43}$/.test(code)) setInvite(code);
    setOpen(true);
  }, []);
  useEffect(() => {
    if (open) heading.current?.focus();
  }, [open, setup]);

  function close() {
    setOpen(false);
    setSetup({});
    setInvite("");
    setMessage("");
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = event.currentTarget;
    const fields = new FormData(form);
    const password = fields.get("password");
    if (password !== fields.get("repeat")) {
      setMessage(t("The two passwords do not match.", "دو رمز یکسان نیستند.", "دواړه پټنومونه یو شان نه دي."));
      return;
    }
    setBusy(true);
    setMessage("");
    try {
      const result = await apiFetch<Activation>("auth/staff/activate/", {
        method: "POST", body: JSON.stringify({
          email: fields.get("email"), password, ticket: setup.confirmation || fields.get("ticket"),
          ...(setup.confirmation ? { code: fields.get("code") } : {})
        })
      });
      if (!result.confirmation && !result.recovery_codes?.length && !result.activated) throw Error();
      if (result.recovery_codes || result.activated) form.reset();
      setInvite("");
      setSetup(result);
    } catch (error) {
      if (error instanceof ApiError && error.fields.password) {
        setMessage(t(
          "Choose a stronger password of at least eight characters without surrounding spaces.",
          "رمز قوی‌تر با حداقل هشت نویسه و بدون فاصله در اول و آخر انتخاب کنید.",
          "لږ تر لږه اته توري لرونکی پیاوړی پټنوم وټاکئ او په پیل یا پای کې تشه مه پرېږدئ."
        ));
      } else {
        setMessage(t(
          "Check your email, password and current code. If the invitation has expired or was already opened, request a fresh one.",
          "ایمیل، رمز و کد فعلی خود را بررسی کنید. اگر دعوت منقضی شده یا قبلاً باز شده، دعوت تازه بخواهید.",
          "خپل برېښنالیک، پټنوم او اوسنی کوډ وګورئ. که بلنه ختمه شوې یا مخکې پرانیستل شوې وي، نوې بلنه وغواړئ."
        ));
      }
    } finally {
      setBusy(false);
    }
  }

  if (!open) return <button className="staff-secondary-action" type="button" onClick={() => setOpen(true)}>{action}</button>;
  const done = !!(setup.activated || setup.recovery_codes);
  return <form className="auth-card" autoComplete="off" method="post" onSubmit={submit}>
    <h2 ref={heading} tabIndex={-1}>{done
      ? t("Access is ready", "دسترسی آماده است", "لاسرسی چمتو دی")
      : setup.confirmation ? t("Confirm your identity", "تأیید هویت", "خپل هویت تایید کړئ") : action}</h2>
    {done ? <>
      {setup.recovery_codes && <>
        <p>{t("Save these one-use recovery codes privately. They appear once.", "این کدهای یک‌بارمصرف بازیابی را در جای امن نگه دارید. تنها یک بار نمایش داده می‌شوند.", "دا یوځلي کوډونه خوندي وساتئ، یوازې یو ځل ښکاري.")}</p>
        <ul className={style.codes} dir="ltr">{setup.recovery_codes.map(value => <li key={value}><code>{value}</code></li>)}</ul>
      </>}
      <p role="status">{t("Sign in with a fresh authenticator code. Couriers can now use their app.", "با کد تازهٔ برنامهٔ تأیید وارد شوید. پیک‌ها اکنون از برنامهٔ خود استفاده کنند.", "د تاییدوونکي اپ په نوي کوډ ننوځئ. لېږدوونکي اوس خپل اپ کارولی شي.")}</p>
    </> : <>
      {!setup.confirmation && <p>{t(
        "Use your private invitation and email. Choose a personal password. Owners activating an existing account must enter its current password.",
        "کد دعوت خصوصی و ایمیل خود را وارد کرده، رمز شخصی انتخاب کنید. مالک برای فعال‌سازی حساب قبلی باید رمز فعلی آن را وارد کند.",
        "د خپلې بلنې کوډ او برېښنالیک ولیکئ او شخصي پټنوم وټاکئ. مالک دې د پخواني حساب لپاره اوسنی پټنوم وکاروي."
      )}</p>}
      <div hidden={!!setup.confirmation}>
        <p>{t("Lost your authenticator? Use one saved recovery code here with your existing email and current password to replace it.",
          "اگر برنامهٔ تأیید را از دست داده‌اید، برای تعویض آن یک کد بازیابی ذخیره‌شده، ایمیل و رمز فعلی خود را این‌جا وارد کنید.",
          "که مو تاییدوونکی اپ له لاسه ورکړی، د بدلولو لپاره دلته خوندي شوی کوډ، برېښنالیک او اوسنی پټنوم ولیکئ.")}</p>
        <label>{t("Private activation or recovery code", "کد خصوصی فعال‌سازی یا بازیابی", "د فعالولو یا بېرته اخیستلو شخصي کوډ")}
          <input type="password" dir="ltr" required={!setup.confirmation} name="ticket" defaultValue={invite} maxLength={128} autoComplete="off"/>
        </label>
        <label>{label("email")}<input type="email" dir="ltr" name="email" required autoComplete="off" /></label>
        <label>{label("password")}<input type="password" dir="ltr" name="password" required autoComplete="new-password" maxLength={1024}/></label>
        <label>{t("Repeat password", "تکرار رمز", "پټنوم بیا ولیکئ")}<input type="password" dir="ltr" name="repeat" required autoComplete="new-password" maxLength={1024}/></label>
      </div>
      {setup.secret && <>
        <p>{t("In your authenticator, add a time-based account for Darmalton. Enter this setup key privately. Finish within 15 minutes.", "در برنامهٔ تأیید، برای درملتون حساب زمان‌دار اضافه کنید. این کلید را خصوصی وارد کنید و در ۱۵ دقیقه کار را به پایان برسانید.", "په تاییدوونکي اپ کې د درملتون لپاره وختي حساب جوړ کړئ. دا کیلي پټه ولیکئ او په ۱۵ دقیقو کې کار بشپړ کړئ.")}</p>
        <code className={style.key} dir="ltr">{setup.secret}</code>
      </>}
      {setup.confirmation && <label>{setup.existing
        ? t("Authenticator or recovery code", "کد برنامهٔ تأیید یا کد بازیابی", "د تاییدوونکي اپ یا بېرته اخیستلو کوډ")
        : t("Six-digit authenticator code", "کد شش‌رقمی برنامهٔ تأیید", "د تاییدوونکي اپ شپږ عددي کوډ")}
        <input dir="ltr" name="code" required autoComplete="one-time-code" inputMode={setup.existing ? "text" : "numeric"} pattern={setup.existing ? "([0-9]{6}|[A-Fa-f0-9]{16})" : "[0-9]{6}"}/>
      </label>}
      {message && <p role="alert" className="form-error">{message}</p>}
      <button className="primary wide" disabled={busy}>{busy
        ? t("Checking…", "در حال بررسی…", "کتنه روانه ده…")
        : setup.confirmation ? t("Activate access", "فعال‌سازی دسترسی", "لاسرسی فعال کړئ") : t("Continue", "ادامه", "دوام")}</button>
    </>}
    <button className="staff-secondary-action" type="button" disabled={busy} onClick={close}>
      {t("Back to sign in", "بازگشت به ورود", "بېرته ننوتلو ته")}
    </button>
  </form>;
}
