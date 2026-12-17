"use client";

// Profile rows and paired actions adapted from Persian Shop, app/account/page.tsx.
import Link from "next/link";
import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";

import { ApiError, apiFetch } from "@/lib/api";
import { loginPath } from "@/lib/auth-navigation";
import { accountError } from "@/lib/account-feedback";
import { AccountShell } from "@/components/AccountShell";
import { useLocale } from "@/components/LocaleProvider";
import { useFavorites } from "@/components/FavoritesProvider";
import { words } from "@/lib/design-copy";
import { CareIcon } from "@/components/design/CareIcon";
import { formatNumber, type Locale } from "@/lib/locale";
import type { Address, Order, PageResult, Prescription, User } from "@/lib/types";
import styles from "@/components/AccountShell.module.css";

export default function AccountPage() {
  const [user, setUser] = useState<User | null>(null);
  const [addressCount, setAddressCount] = useState<number | null>(null);
  const [orderCount, setOrderCount] = useState<number | null>(null);
  const [rxCount, setRxCount] = useState<number | null>(null);
  const { ids } = useFavorites();
  const [error, setError] = useState("");
  const router = useRouter();
  const { locale, setLocale, t } = useLocale();

  useEffect(() => {
    let current = true;
    function countFailure(err: unknown) {
      if (err instanceof ApiError && err.status === 401) throw err;
      return null;
    }
    Promise.all([
      apiFetch<User>("auth/me/"),
      apiFetch<PageResult<Address>>("addresses/?page_size=1").catch(countFailure),
      apiFetch<PageResult<Order>>("orders/?page_size=1").catch(countFailure),
      apiFetch<PageResult<Prescription>>("prescriptions/?page_size=1").catch(countFailure)
    ])
      .then(([currentUser, addresses, orders, prescriptions]) => {
        if (!current) return;
        setUser(currentUser);
        setAddressCount(addresses?.count ?? null);
        setOrderCount(orders?.count ?? null);
        setRxCount(prescriptions?.count ?? null);
        setError("");
      })
      .catch((err) => {
        if (!current) return;
        if (err instanceof ApiError && err.status === 401) router.push(loginPath("/account"));
        else setError(accountError(err, locale, t("connection")));
      });
    return () => { current = false; };
  }, [locale, router, t]);

  async function handleLogout() {
    try {
      const response = await fetch("/api/auth/logout", { method: "POST" });
      if (response.ok) {
        window.google?.accounts.id.disableAutoSelect();
        router.push("/");
        router.refresh();
        return;
      }
    } catch {
      // No successful logout was confirmed. Stay here and let the owner retry.
    }
    setError(words(locale, "Sign out failed. Please try again.", "خروج از حساب انجام نشد. دوباره کوشش کنید.", "له حسابه وتل ناکام شول. بیا هڅه وکړئ."));
  }

  const rows = [
    { label: words(locale, "Full name", "نام و تخلص", "نوم او تخلص"), value: [user?.first_name, user?.last_name].filter(Boolean).join(" "), dir: "auto" },
    { label: t("email"), value: user?.email, dir: "ltr" },
    { label: t("phone"), value: user?.phone, dir: "ltr" }
  ] as const;

  return (
    <section className="page-section">
      <AccountShell>
        <div className={styles.profile}>
          <header className={styles.heading}>
            <h1>{t("account")}</h1>
            {user && <button type="button" className="secondary" onClick={handleLogout}>{t("logout")}</button>}
          </header>
          {error && <p role="alert" className="form-error">{error}</p>}
          {!user && !error && <div className="loading" role="status">{t("loading")}</div>}
          {user && <>
            <dl className={styles.rows}>
              {rows.map((row) => (
                <div key={row.label}>
                  <dt>{row.label}</dt>
                  <dd>{row.value ? <bdi dir={row.dir}>{row.value}</bdi> : t("unspecified")}</dd>
                </div>
              ))}
              <div>
                <dt><label htmlFor="profile-language">{t("language")}</label></dt>
                <dd><select id="profile-language" value={locale} onChange={e => setLocale(e.target.value as Locale)}>
                  <option value="fa-AF">دری</option><option value="ps-AF">پښتو</option><option value="en">English</option>
                </select></dd>
              </div>
            </dl>
            <div className={styles.profileActions}>
              <Link className="button secondary" href="/account/profile"><CareIcon name="account" size={18} />{words(locale, "Edit profile", "ویرایش پروفایل", "پېژندپاڼه سمه کړئ")}</Link>
              <Link className="button" href="/account/orders"><CareIcon name="orders" size={18} />{t("orders")}{orderCount !== null && ` (${formatNumber(orderCount, locale)})`}</Link>
            </div>
            <div className={styles.shortcuts}>
              {([
                ["/account/addresses", "home", t("addresses"), addressCount],
                ["/account/prescriptions", "rx", t("rxList"), rxCount],
                ["/favorites", "heart", t("favorites"), ids?.length ?? null],
                ["/account/support", "support", t("support"), null]
              ] as const).map(([href, icon, label, count]) =>
                <Link key={href} href={href}>
                  <CareIcon name={icon} size={18} /><span>{label}</span>
                  {count !== null && <b>{formatNumber(count, locale)}</b>}
                  <CareIcon name={locale === "en" ? "right" : "back"} size={16} />
                </Link>
              )}
            </div>
          </>}
        </div>
      </AccountShell>
    </section>
  );
}
