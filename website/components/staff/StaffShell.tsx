"use client";

// OrbynAdmin's grouped workspace and mobile sheet, adapted to the existing staff session.
// Attribution, source revision and MIT notice in docs/operational/STAFF.md.
import Image from "next/image";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { createContext, useContext, useEffect, useRef, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { apiFetch } from "@/lib/api";
import { isStaffRole, staffLoginPath } from "@/lib/auth-navigation";
import { staffNavigation, staffNavigationForRole } from "@/lib/staff-navigation";
import type { Locale } from "@/lib/locale";
import type { User } from "@/lib/types";
import { StaffIcon } from "./StaffIcon";
import { useStaffText } from "./worklist";
import { applyPreferences,readPreferences } from "@/lib/staff-preferences";

const Profile = createContext<User | null>(null);
export function useStaffProfile() {
  const user = useContext(Profile);
  if (!user) throw Error("Staff profile is unavailable");
  return user;
}

export function StaffShell({ children }: { children: React.ReactNode }) {
  const t = useStaffText();
  const { locale, setLocale } = useLocale();
  const pathname = usePathname();
  const router = useRouter();
  const [profile, setProfile] = useState<{ path: string; user: User }>();
  const [dark, setDark] = useState(false);
  const [query, setQuery] = useState("");
  const [logoutError, setLogoutError] = useState(false);
  const drawer = useRef<HTMLDialogElement>(null);
  const loginPage = pathname === "/staff/login";
  const user = profile?.path === pathname ? profile.user : null;

  useEffect(() => {
    applyPreferences(readPreferences());
    try { setDark(localStorage.getItem("darmalton-staff-theme") === "dark"); } catch { /* session only */ }
  }, []);
  useEffect(() => {
    setProfile(undefined);
    setQuery("");
    if (loginPage) return;
    const controller = new AbortController();
    apiFetch<User>("auth/me/", { signal: controller.signal }).then(account => {
      if (controller.signal.aborted) return;
      if (!isStaffRole(account.role)) return router.replace(staffLoginPath(pathname, "forbidden"));
      if (account.role === "COURIER" && pathname !== "/staff/deliveries") return router.replace("/staff/deliveries");
      setProfile({ path: pathname, user: account });
    }).catch(() => {
      if (!controller.signal.aborted) router.replace(staffLoginPath(pathname));
    });
    return () => controller.abort();
  }, [loginPage, pathname, router]);

  async function logout() {
    try {
      const response = await fetch("/api/auth/logout", { method: "POST" });
      if (!response.ok) throw Error();
      setProfile(undefined);
      router.replace("/");
      router.refresh();
    } catch { setLogoutError(true); }
  }

  const themeLabel = dark ? t("Light theme", "نمای روشن", "روښانه بڼه") : t("Dark theme", "نمای تاریک", "تیاره بڼه");
  const controls = <>
    <select className="ops-language" aria-label={t("Language", "زبان", "ژبه")} value={locale}
      onChange={event => setLocale(event.target.value as Locale)}>
      <option value="fa-AF">دری</option><option value="ps-AF">پښتو</option><option value="en">English</option>
    </select>
    <button className="ops-icon" title={themeLabel} aria-label={themeLabel} type="button" onClick={() => {
      try { localStorage.setItem("darmalton-staff-theme", dark ? "light" : "dark"); } catch { /* session only */ }
      setDark(!dark);
    }}><StaffIcon name={dark ? "sun" : "moon"}/></button>
  </>;
  const theme = dark ? "dark" : "light";
  if (loginPage) return <div className="ops ops-login" data-theme={theme}><div className="ops-controls">{controls}</div>{children}</div>;
  if (!user) return <div className="staff-gate" role="status"><span className="staff-loader" />
    <strong>{t("Checking access…", "در حال بررسی دسترسی…", "لاسرسی کتل کېږي…")}</strong></div>;

  const groups = staffNavigationForRole(user.role, user.can_review_prescriptions === true);
  const role = user.role === "ADMIN" ? t("Administrator", "مدیر", "مدیر") :
    user.role === "PHARMACIST" ? t("Pharmacist", "فارمسست", "درمل جوړونکی") :
    user.role === "COURIER" ? t("Courier", "پیک", "لېږدوونکی") : t("Staff", "کارمند", "کارکوونکی");
  const menu = t("Workspace menu", "منوی کار", "د کار غورنۍ");
  const close = t("Close", "بستن", "تړل");
  const current = staffNavigation.find(([href]) => href === pathname);
  const filtered = groups.map(group => ({ ...group, items: group.items.filter(([, label]) =>
    t(...label).toLowerCase().includes(query.trim().toLowerCase())) })).filter(group => group.items.length);
  const navigation = <>
    <div className="ops-brand">
      <Image src="/branding/brand-bag-mark.png" width={46} height={46} alt="" priority/>
      <div><strong>{t("Darmalton", "درملتون", "درملتون")}</strong><small>{role}</small></div>
    </div>
    {groups.length > 2 && <label className="ops-nav-search"><StaffIcon name="search" size={17}/>
      <input type="search" value={query} onChange={e => setQuery(e.target.value)}
        aria-label={t("Filter tools", "جستجوی ابزار", "وسیلې ولټوئ")} placeholder={t("Find a tool", "جستجوی ابزار", "وسیلې ولټوئ")}/></label>}
    <nav aria-label={menu}>
      {filtered.map(group => <section key={group.label[0]}>
        <h2>{t(...group.label)}</h2>
        {group.items.map(([href, label, icon]) => {
          const moreSpecificMatch = staffNavigation.some(([candidate]) => candidate.startsWith(href + "/") &&
            (pathname === candidate || pathname.startsWith(candidate + "/")));
          const active = pathname === href || (href !== "/staff" && !moreSpecificMatch && pathname.startsWith(href + "/"));
          return <Link key={href} href={href} aria-current={active ? "page" : undefined}
            onClick={() => drawer.current?.close()} prefetch={false}><StaffIcon name={icon}/>{t(...label)}</Link>;
        })}
      </section>)}
      {!filtered.length && <p>{t("No matching tool", "ابزار یافت نشد", "وسیله ونه موندل شوه")}</p>}
    </nav>
    <footer><Link href="/shop"><StaffIcon name="cart"/>{t("Open storefront", "مشاهده فروشگاه", "پلورنځی پرانیزئ")}</Link></footer>
  </>;
  const exit = t("Sign out", "خروج", "وتل");
  return <Profile.Provider value={user}><div className="ops ops-layout" data-theme={theme} dir={locale === "en" ? "ltr" : "rtl"}>
    <a className="ops-skip" href="#ops-content">{t("Skip navigation", "برو به محتوا", "منځپانګې ته ورشئ")}</a>
    <aside className="ops-nav">{navigation}</aside>
    <dialog className="ops-drawer" ref={drawer} aria-label={menu}>
      <button className="ops-icon" type="button" aria-label={close} onClick={() => drawer.current?.close()}><StaffIcon name="close"/></button>
      <div className="ops-nav">{navigation}</div>
    </dialog>
    <div className="ops-work">
      <header className="ops-bar">
        <button className="ops-icon ops-menu" type="button" aria-label={menu} aria-haspopup="dialog"
          onClick={() => drawer.current?.showModal()}><StaffIcon name="menu"/></button>
        <strong>{current ? t(...current[1]) : role}</strong>
        <div className="ops-controls">{controls}
          <bdi className="ops-name">{user.first_name || role}</bdi>
          <button className="ops-icon" type="button" title={exit} aria-label={exit} onClick={logout}><StaffIcon name="logout"/></button>
        </div>
      </header>
      {logoutError && <p role="alert">{t("Could not sign out. Try again.", "خروج ممکن نشد. دوباره کوشش کنید.", "وتل ناکام شول. بیا هڅه وکړئ.")}</p>}
      <div id="ops-content" tabIndex={-1}>{children}</div>
    </div>
  </div></Profile.Provider>;
}
