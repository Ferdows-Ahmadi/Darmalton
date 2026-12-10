"use client";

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
import { CareIcon, type CareIconName } from "@/components/design/CareIcon";
import { formatNumber, type Locale } from "@/lib/locale";
import type { Address, Order, PageResult, Prescription, User } from "@/lib/types";

export default function AccountPage() {
  const [user, setUser] = useState<User | null>(null);
  const [addressCount, setAddressCount] = useState(0);
  const [orderCount, setOrderCount] = useState(0);
  const [rxCount,setRxCount]=useState<number|null>(null);
  const {ids}=useFavorites();
  const [error, setError] = useState("");
  const router = useRouter();
  const { locale, setLocale, t } = useLocale();

  useEffect(() => {
    Promise.all([
      apiFetch<User>("auth/me/"),
      apiFetch<PageResult<Address>>("addresses/"),
      apiFetch<PageResult<Order>>("orders/"), apiFetch<PageResult<Prescription>>("prescriptions/?page_size=1").catch(()=>null)
    ])
      .then(([currentUser, addresses, orders, prescriptions]) => {
        setUser(currentUser);
        setAddressCount(addresses.count);
        setOrderCount(orders.count);setRxCount(prescriptions?.count??null);
        setError("");
      })
      .catch((err) => {
        if (err instanceof ApiError && err.status === 401) {
          router.push(loginPath("/account"));
        } else {
          setError(accountError(err, locale, t("connection")));
        }
      });
  }, [locale, router, t]);

  const name = user
    ? [user.first_name, user.last_name].filter(Boolean).join(" ") || t("account")
    : "";

  return (
    <section className="page-section narrow">
      <p className="eyebrow">{t("secure")}</p>
      <h1>{t("account")}</h1>
      <AccountShell>{!user ? (
        <div className={error ? "form-error" : "loading"} role={error ? "alert" : undefined}>{error || t("loading")}</div>
      ) : (
        <>
          <div className="panel profile-card">
            <span className="avatar">
              {(user.first_name[0] || user.email[0]).toUpperCase()}
            </span>
            <div>
              <h2>{name}</h2>
              <p dir="ltr">{user.email}</p>
              <p dir="ltr">{user.phone || t("unspecified")}</p>
            </div>
          </div>
          <div className="account-stats care-account-stats">
            {([["/orders","orders",t("orders"),orderCount],["/account/prescriptions","rx",t("rxList"),rxCount],["/favorites","heart",t("favorites"),ids?.length??null]] as const).map(([href,icon,label,count])=><Link key={href} href={href}><CareIcon name={icon}/><span>{label}</span>{count!==null&&<strong>{formatNumber(count,locale)}</strong>}</Link>)}
          </div>
          <div className="profile-menu care-profile-menu">
            {([["/account/profile","account",t("profile")],["/account/addresses","orders",t("addresses")+" · "+formatNumber(addressCount,locale)],["/account/notifications","bell",t("notifications")],["/cart","cart",t("cart")],["/contact","support",t("support")],["/about","categories",t("about")]] as const).map(([href,icon,label])=><Link key={href} href={href}><CareIcon name={icon as CareIconName} size={19}/><span>{label}</span><CareIcon name="right" size={16}/></Link>)}
            <div><CareIcon name="orders" size={19}/><span>{t("payment")}</span><b>{t("cod")}</b></div>
            <label><CareIcon name="categories" size={19}/><span>{t("language")}</span><select value={locale} aria-label={t("language")} onChange={e=>setLocale(e.target.value as Locale)}><option value="en">English</option><option value="fa-AF">دری</option><option value="ps-AF">پښتو</option></select></label>
            <button type="button" className="danger-link" onClick={async()=>{const r=await fetch("/api/auth/logout",{method:"POST"});if(r.ok){window.google?.accounts.id.disableAutoSelect();router.push("/");router.refresh()}else setError(words(locale,"Sign out failed. Please try again.","خروج از حساب انجام نشد. دوباره کوشش کنید.","له حسابه وتل ناکام شول. بیا هڅه وکړئ."))}}>{t("logout")}</button>{error&&<p role="alert">{error}</p>}
          </div>
        </>
      )}</AccountShell>
    </section>
  );
}
