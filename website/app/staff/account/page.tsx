"use client";
import { useState } from "react";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { useStaffText } from "@/components/staff/worklist";
import { apiFetch } from "@/lib/api";
export default function Account() {
  const user = useStaffProfile();
  const t = useStaffText();
  const [busy, save] = useState(false),
    [message, show] = useState("");
  return (
    <section className="ops-page">
      <header className="ops-heading">
        <h1>{t("My account", "حساب من", "زما حساب")}</h1>
      </header>
      <article className="ops-box">
        <h2>
          <bdi>{[user.first_name, user.last_name].join(" ")}</bdi>
        </h2>
        <bdi>{user.email}</bdi>
        <bdi>{user.phone}</bdi>
      </article>
      <form
        id="security"
        className="ops-box"
        onSubmit={async (e) => {
          e.preventDefault();
          const form = e.currentTarget;
          if (busy) return;
          save(true);
          show("");
          try {
            await apiFetch("auth/me/change-password/", {
              method: "POST",
              body: JSON.stringify(Object.fromEntries(new FormData(form))),
            });
            form.reset();
            show(
              t(
                "Password changed. Sign in again with your new password.",
                "رمز تغییر کرد. با رمز جدید وارد شوید.",
                "پټنوم بدل شو. له نوي پټنوم سره ننوځئ.",
              ),
            );
          } catch {
            show(
              t(
                "Check the current password and choose a strong new one.",
                "رمز فعلی را بررسی کنید و یک رمز قوی انتخاب کنید.",
                "اوسنی پټنوم وګورئ او پیاوړی نوی پټنوم غوره کړئ.",
              ),
            );
          } finally {
            save(false);
          }
        }}
      >
        <h2>{t("Account security", "امنیت حساب", "د حساب خوندیتوب")}</h2>
        <div className="ops-fields">
          <label>
            {t("Current password", "رمز فعلی", "اوسنی پټنوم")}
            <input name="current_password" autoComplete="current-password" type="password" required />
          </label>
          <label>
            {t("New password", "رمز جدید", "نوی پټنوم")}
            <input name="new_password" autoComplete="new-password" type="password" minLength={8} required />
          </label>
        </div>
        <div>
          <button disabled={busy} className="ops-btn primary">
            {t("Change password", "تغییر رمز", "پټنوم بدل کړئ")}
          </button>
        </div>
        {message && <p role="status">{message}</p>}
      </form>
    </section>
  );
}
