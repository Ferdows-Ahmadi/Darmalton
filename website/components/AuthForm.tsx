"use client";

// Customer layout adapted from Persian Shop app/login and app/register.
// Shared authentication and staff access retain the original Django contract.
import { isOrderingOpen } from "@/lib/storefront-policy";
import Link from "next/link";
import Image from "next/image";
import { FormEvent, useCallback, useState } from "react";
import { useRouter } from "next/navigation";

import { useFormFeedback } from "./useFormFeedback";
import { GoogleSignInButton } from "@/components/GoogleSignInButton";
import {
  isStaffRole,
  postLoginPath
} from "@/lib/auth-navigation";
import { synchronizeGuestCart } from "@/lib/guest-cart";
import { accountValidation } from "@/lib/account-feedback";
import type { User } from "@/lib/types";
import { useLocale } from "./LocaleProvider";
import styles from "./AuthForm.module.css";

type AuthErrorPayload = {
  user?: User;
  verification_required?: boolean;
  error?: {
    fields?: Record<string, unknown>;
    code?: string;
    message?: string;
  };
};

const googleErrorMessages: Record<string, [string, string, string]> = {
  google_link_required: [
    "For account safety, sign in with your password before linking Google.",
    "برای حفاظت حساب، نخست با رمز عبور وارد شوید؛ سپس حساب گوگل را پیوند دهید.",
    "د حساب د خوندیتوب لپاره لومړی په پټنوم ننوځئ، بیا ګوګل ونښلوئ."
  ],
  google_email_unverified: [
    "Your Google account must provide a verified email address.",
    "حساب گوگل باید یک ایمیل تأییدشده داشته باشد.",
    "ستاسو ګوګل حساب باید تایید شوی برېښنالیک ولري."
  ],
  invalid_google_token: [
    "Google could not verify this sign-in. Try again.",
    "گوگل نتوانست این ورود را تأیید کند. دوباره کوشش کنید.",
    "ګوګل دا ننوتل تایید نه کړای شول. بیا هڅه وکړئ."
  ],
  google_sign_in_unavailable: [
    "Google sign-in is temporarily unavailable. Try again later.",
    "ورود با گوگل فعلاً در دسترس نیست. کمی بعد دوباره کوشش کنید.",
    "په ګوګل ننوتل اوس نشته. لږ وروسته بیا هڅه وکړئ."
  ],
  inactive_account: [
    "This account is inactive. Contact support.",
    "این حساب غیرفعال است. با پشتیبانی تماس بگیرید.",
    "دا حساب غیر فعال دی. له ملاتړ سره اړیکه ونیسئ."
  ]
};

export function AuthForm({
  mode,
  googleClientId,
  returnTo,
  audience = "customer"
}: {
  mode: "login" | "register";
  googleClientId: string;
  returnTo?: string;
  audience?: "customer" | "staff";
}) {
  const router = useRouter();
  const { locale, t } = useLocale();
  const feedback = useFormFeedback(locale);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [pendingEmail, setPendingEmail] = useState("");
  const [mailStatus, setMailStatus] = useState("");
  const accountText = (en: string, fa: string, ps: string) =>
    locale === "en" ? en : locale === "fa-AF" ? fa : ps;
  const customerCopy = locale === "en"
    ? { secure: "Secure customer access", create: "Create your account", welcome: "Welcome back", registerBody: "Enter your details to get started.", loginBody: "Sign in with your Darmalton account.", returnNote: "You’ll return to the previous page after signing in.", first: "First name", last: "Last name", phone: "Phone number (optional)", wait: "Please wait…", createButton: "Create account", loginButton: "Sign in", or: "or", registered: "Already registered?", new: "New to Darmalton?", continue: "Continue without signing in", invalid: "Check the information and try again.", connection: "Could not connect to the server. Check your connection.", googleMissing: "Google did not return valid sign-in information. Try again.", googleChanged: "Google sign-in settings changed. Refresh the page.", googleLoad: "Google sign-in could not load. Check your connection." }
    : locale === "fa-AF"
      ? { secure: "دسترسی امن مشتری", create: "ایجاد حساب کاربری", welcome: "خوش آمدید", registerBody: "برای ایجاد حساب، معلومات خود را وارد کنید.", loginBody: "با حساب درملتون خود وارد شوید.", returnNote: "پس از ورود به صفحهٔ قبلی برمی‌گردید.", first: "نام", last: "تخلص", phone: "شماره تماس (اختیاری)", wait: "لطفاً منتظر بمانید…", createButton: "ایجاد حساب", loginButton: "ورود", or: "یا", registered: "قبلاً ثبت‌نام کرده‌اید؟", new: "حساب کاربری ندارید؟", continue: "ادامه بدون ورود", invalid: "معلومات واردشده را بررسی و دوباره کوشش کنید.", connection: "ارتباط با سرور برقرار نشد. اتصال اینترنت را بررسی کنید.", googleMissing: "گوگل معلومات معتبر ورود را برنگرداند. دوباره کوشش کنید.", googleChanged: "تنظیمات ورود با گوگل تغییر کرده است. صفحه را تازه کنید.", googleLoad: "بارگذاری ورود با گوگل ممکن نشد. اتصال اینترنت را بررسی کنید." }
      : { secure: "د پېرودونکي خوندي لاسرسی", create: "حساب جوړ کړئ", welcome: "ښه راغلاست", registerBody: "د حساب جوړولو لپاره خپل معلومات ولیکئ.", loginBody: "د خپل درملتون حساب ته ننوځئ.", returnNote: "له ننوتلو وروسته بېرته پخوانۍ پاڼې ته ستنېږئ.", first: "نوم", last: "تخلص", phone: "د اړیکې شمېره (اختیاري)", wait: "لږ انتظار وکړئ…", createButton: "حساب جوړول", loginButton: "ننوتل", or: "یا", registered: "مخکې مو حساب جوړ کړی؟", new: "په درملتون کې نوي یاست؟", continue: "له ننوتلو پرته دوام", invalid: "معلومات وګورئ او بیا هڅه وکړئ.", connection: "له سرور سره اړیکه ونه شوه. خپله اړیکه وګورئ.", googleMissing: "ګوګل د ننوتلو سم معلومات ورنه کړل. بیا هڅه وکړئ.", googleChanged: "د ګوګل ننوتلو امستنې بدلې شوې. پاڼه تازه کړئ.", googleLoad: "په ګوګل ننوتل پورته نه شول. خپله اړیکه وګورئ." };

  const finishAuthentication = useCallback(async (profile?: User) => {
    if (audience === "staff" && !isStaffRole(profile?.role)) {
      await fetch("/api/auth/logout", { method: "POST" });
      setError(
        locale === "en" ? "Sign in with a staff account to use this portal." :
        locale === "ps-AF" ? "دې برخې ته د کارکوونکي په حساب ننوځئ." :
        "این حساب اجازه دسترسی به پنل کارمندان را ندارد. با حساب کارمند وارد شوید."
      );
      return;
    }
    if (audience === "customer" && isOrderingOpen()) {
      try {
        await synchronizeGuestCart();
      } catch {
        // Remaining guest lines stay on this device and can be retried from the cart.
      }
    }
    const destination = postLoginPath(profile?.role, audience, returnTo);
    if (!destination) return;
    router.replace(destination);
    router.refresh();
  }, [audience, locale, returnTo, router]);

  const submitGoogle = useCallback(
    async (credential: string) => {
      setBusy(true);
      setError("");
      try {
        const response = await fetch("/api/auth/google", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ id_token: credential })
        });
        const payload = (await response
          .json()
          .catch(() => ({}))) as AuthErrorPayload;
        if (response.ok) {
          await finishAuthentication(payload.user);
          return;
        }
        const code = payload.error?.code || "";
        const message = googleErrorMessages[code];
        setError(message?.[locale === "en" ? 0 : locale === "fa-AF" ? 1 : 2] || customerCopy.invalid);
      } catch {
        setError(customerCopy.connection);
      } finally {
        setBusy(false);
      }
    },
    [customerCopy.connection, customerCopy.invalid, finishAuthentication, locale]
  );

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const element = event.currentTarget;
    feedback.clear();
    setBusy(true);
    setError("");
    try {
      const form = new FormData(element);
      const body = Object.fromEntries(form.entries());
      if (!body.mfa_code) delete body.mfa_code;
      if (mode === "register") body.preferred_language = locale === "fa-AF" ? "fa" : locale === "ps-AF" ? "ps" : "en";
      const response = await fetch(`/api/auth/${mode}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body)
      });
      const payload = (await response
        .json()
        .catch(() => ({}))) as AuthErrorPayload;
      if (audience === "staff" && payload.error?.code === "staff_mfa_required") {
        setError(accountText("Enter a valid authenticator or recovery code.", "کد معتبر برنامهٔ تأیید یا کد بازیابی را وارد کنید.", "د تاییدوونکي اپ یا د بېرته ترلاسه کولو سم کوډ ولیکئ."));
        element.querySelector<HTMLInputElement>('[name="mfa_code"]')?.focus();
      } else if (audience === "staff" && payload.error?.code === "staff_enrollment_required") {
        setError(accountText("Contact your administrator to enroll an authenticator.", "برای فعال‌کردن تأیید دومرحله‌ای با مسئول سیستم تماس بگیرید.", "د دوه پړاوه تایید د فعالولو لپاره د سیسټم له مسؤل سره اړیکه ونیسئ."));
      } else if (payload.verification_required || payload.error?.code === "email_verification_required") {
        setPendingEmail(String(body.email || ""));
        setMailStatus("");
        setError(locale === "en" ? "Confirm the link in your email before signing in." :
          locale === "fa-AF" ? "پیش از ورود، لینک تأیید را در ایمیل خود باز کنید." : "له ننوتلو مخکې په خپل برېښنالیک کې لینک تایید کړئ.");
      } else if (payload.error?.code === "account_email_unavailable") {
        setError(locale === "en" ? "Account email is temporarily unavailable. Try again later." :
          locale === "fa-AF" ? "ارسال ایمیل فعلاً در دسترس نیست. بعداً کوشش کنید." : "اوس برېښنالیک نشي لېږل کېدای. وروسته بیا هڅه وکړئ.");
      } else if (response.ok) {
        await finishAuthentication(payload.user);
      } else {
        if (!feedback.show(element, payload.error?.fields)) {
          const rejectedCredentials = mode === "login" && (response.status === 400 || response.status === 401);
          setError(response.status === 429
            ? (locale === "en" ? "Please wait a moment and try again." : locale === "fa-AF" ? "لطفاً کمی صبر کنید و دوباره کوشش کنید." : "لږ تم شئ او بیا هڅه وکړئ.")
            : rejectedCredentials ? (locale === "en" ? "Check your email and password and try again." : locale === "fa-AF" ? "ایمیل و رمز عبور را بررسی کنید و دوباره کوشش کنید." : "برېښنالیک او پټنوم وګورئ او بیا هڅه وکړئ.") : customerCopy.invalid);
        }
      }
    } catch {
      setError(customerCopy.connection);
    } finally {
      setBusy(false);
    }
  }

  const register = mode === "register";
  const form = (
    <form method="post" className={`auth-card${audience === "customer" ? ` ${styles.card}` : ""}`} onSubmit={submit}
      onInvalidCapture={event => {
        if (audience === "customer" && event.target instanceof HTMLInputElement) event.target.setCustomValidity(accountValidation(event.target.validity, locale));
      }}
      onInputCapture={event => {
        if (audience === "customer" && event.target instanceof HTMLInputElement) event.target.setCustomValidity("");
      }}
    >
      {audience === "staff" && <>
        <Image
          className="auth-brand"
          src="/brand/darmalton-logo.png"
          alt={locale === "en" ? "Darmalton" : "درملتون"}
          width={160}
          height={64}
          priority
        />
        <p className="eyebrow">{accountText("Secure staff access", "دسترسی امن کارمندان", "د کارکوونکو خوندي لاسرسی")}</p>
        <h1>{accountText("Staff sign in", "ورود به پنل کارمندان", "د کارکوونکو ننوتل")}</h1>
        <p className="muted">{accountText("Use your staff account.", "با حساب کارمندی خود وارد شوید.", "په خپل کاري حساب ننوځئ.")}</p>
      </>}
      {returnTo && (
        <p className="auth-return-note">
          {audience === "staff" ? accountText("Signing in returns you to the previous page.", "پس از ورود به همان بخش قبلی برمی‌گردید.", "له ننوتلو وروسته مخکینۍ پاڼې ته ستنېږئ.") : customerCopy.returnNote}
        </p>
      )}
      {register && (
        <div className="two-columns">
          <label>
            <span>{customerCopy.first}</span>
            <input name="first_name" required autoComplete="given-name" {...feedback.props("first_name")} />
            {feedback.message("first_name")}
          </label>
          <label>
            <span>{customerCopy.last}</span>
            <input name="last_name" required autoComplete="family-name" {...feedback.props("last_name")} />
            {feedback.message("last_name")}
          </label>
        </div>
      )}
      <label>
        <span>{t("email")}</span>
        <input
          dir="ltr"
          type="email"
          name="email"
          required
          autoComplete="email" {...feedback.props("email")}
        />
            {feedback.message("email")}
      </label>
      {register && (
        <label>
          <span>{customerCopy.phone}</span>
          <input dir="ltr" name="phone" type="tel" autoComplete="tel" {...feedback.props("phone")} />
            {feedback.message("phone")}
        </label>
      )}
      <label>
        <span>{t("password")}</span>
        <input
          dir="ltr"
          type="password"
          name="password"
          minLength={register ? 8 : undefined}
          required
          autoComplete={register ? "new-password" : "current-password"} {...feedback.props("password")}
        />
            {feedback.message("password")}
      </label>
      {audience === "staff" && (
        <label>
          <span>{accountText("Authenticator or recovery code", "کد برنامهٔ تأیید یا بازیابی", "د تاییدوونکي اپ یا د بېرته ترلاسه کولو کوډ")}</span>
          <input dir="ltr" name="mfa_code" type="password" autoComplete="one-time-code" maxLength={64} />
        </label>
      )}
      {!register && audience === "customer" && (
        <Link className={styles.forgot} href="/forgot-password">{t("forgot")}</Link>
      )}
      {error && (
        <p className="form-error" role="alert">
          {error}
        </p>
      )}
      {pendingEmail && <div>
        <button type="button" disabled={busy} onClick={async () => {
          setBusy(true);
          try {
            const response = await fetch("/api/backend/auth/email/request", {
              method: "POST", headers: { "Content-Type": "application/json" },
              body: JSON.stringify({ email: pendingEmail, mode: "verify" })
            });
            setMailStatus(response.ok ? accountText("Check your inbox.", "صندوق ایمیل خود را بررسی کنید.", "خپل برېښنالیک وګورئ.") :
              accountText("Please wait and try again.", "کمی صبر کنید و دوباره کوشش کنید.", "لږ تم شئ او بیا هڅه وکړئ."));
          } catch { setMailStatus(customerCopy.connection); }
          finally { setBusy(false); }
        }}>{accountText("Resend verification email", "ارسال دوباره ایمیل تأیید", "د تایید برېښنالیک بیا ولېږئ")}</button>
        <span role="status">{mailStatus}</span>
      </div>}
      <button className="primary wide" disabled={busy}>
        {busy ? customerCopy.wait : register ? customerCopy.createButton : customerCopy.loginButton}
      </button>
      {audience === "customer" && (
        <>
          <div className="auth-divider" aria-hidden="true">
            <span>{customerCopy.or}</span>
          </div>
          <GoogleSignInButton
            clientId={googleClientId}
            mode={mode}
            locale={locale}
            busy={busy}
            onCredential={submitGoogle}
            onError={setError}
            messages={{
              missingCredential: customerCopy.googleMissing,
              configurationChanged: customerCopy.googleChanged,
              loadFailed: customerCopy.googleLoad
            }}
          />
        </>
      )}
      {audience === "staff" && (
        <p className="auth-switch"><Link href="/">{customerCopy.continue}</Link></p>
      )}
    </form>
  );

  if (audience === "staff") return form;

  return (
    <div className={`ps-flow ${styles.container}`}>
      <header>
        <h1>{register ? customerCopy.create : customerCopy.welcome}</h1>
        <p>{register ? customerCopy.registerBody : customerCopy.loginBody}</p>
      </header>
      {form}
      <p className={styles.switch}>
        {register ? customerCopy.registered : customerCopy.new}{" "}
        <Link href={`${register ? "/login" : "/register"}${
          returnTo ? `?${new URLSearchParams({ returnTo }).toString()}` : ""
        }`}>
          {register ? customerCopy.loginButton : customerCopy.createButton}
        </Link>
      </p>
      <Link className={styles.continue} href="/">{customerCopy.continue}</Link>
    </div>
  );
}
