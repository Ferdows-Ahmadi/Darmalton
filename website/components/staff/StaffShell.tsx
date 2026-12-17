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
import { parentPath, type Access, staffNavigation, staffNavigationForRole } from "@/lib/staff-navigation";
import type { Locale } from "@/lib/locale";
import type { User } from "@/lib/types";
import { StaffIcon } from "./StaffIcon";
import { useStaffText } from "./worklist";
import { applyPreferences,readPreferences } from "@/lib/staff-preferences";

const Profile = createContext<(User & {access:Access}) | null>(null);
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
  const [profile, setProfile] = useState<{ path: string; user: User & {access:Access} }>();
  const [dark, setDark] = useState(false);
  const accountMenu=useRef<HTMLDetailsElement>(null);
  const [failed,setFailed]=useState(false);
  useEffect(()=>{
    function dismiss(event:PointerEvent){const el=accountMenu.current;if(el&&!el.contains(event.target as Node))el.open=false;}
    function escape(event:KeyboardEvent){if(event.key==="Escape"&&accountMenu.current)accountMenu.current.open=false;}
    document.addEventListener("pointerdown",dismiss);
    document.addEventListener("keydown",escape);
    return ()=>{document.removeEventListener("pointerdown",dismiss);document.removeEventListener("keydown",escape);};
  },[]);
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
    setFailed(false);
    if (loginPage) return;
    const controller = new AbortController();
    apiFetch<User>("auth/me/", { signal: controller.signal }).then(async account => {
      if (controller.signal.aborted) return;
      if (!isStaffRole(account.role)) return router.replace(staffLoginPath(pathname, "forbidden"));
      if (account.role === "COURIER" && pathname !== "/staff/deliveries") return router.replace("/staff/deliveries");
      if(account.role==="CONTENT" && !pathname.startsWith("/staff/cms/") && pathname!=="/staff/account")return router.replace("/staff/cms/banners");
      try{
        const access=await apiFetch<Access>("staff/access/",{signal:controller.signal});
        if(!controller.signal.aborted)setProfile({path:pathname,user:{...account,access}});
      }catch{if(!controller.signal.aborted)setFailed(true);}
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
  if(failed)return <div className="staff-gate"><p>{t("Could not check your assignments.","دسترسی شما بررسی نشد.","لاسرسی ونه کتل شو.")}</p><button onClick={()=>window.location.reload()}>{t("Try again","کوشش دوباره","بیا هڅه")}</button></div>;
  if (!user) return <div className="staff-gate" role="status"><span className="staff-loader" />
    <strong>{t("Checking access…", "در حال بررسی دسترسی…", "لاسرسی کتل کېږي…")}</strong></div>;

  const {access:a}=user;
  const groups=staffNavigationForRole(user.role,a);
  const admin=user.role==="ADMIN";
  const role=admin?t("Administrator","مدیر","مدیر"):
    user.role==="CONTENT"?t("Content manager","مدیر محتوا","د منځپانګې مدیر"):
    user.role==="PHARMACIST"?t("Pharmacist","فارمسست","درمل جوړونکی"):
    user.role==="COURIER"?t("Courier","پیک","لېږدوونکی"):t("Staff","کارمند","کارکوونکی");
  const menu=t("Workspace menu","منوی کار","د کار غورنۍ");
  const close=t("Close","بستن","تړل");
  const active=parentPath(pathname);
  const current=staffNavigation.find(([href])=>href===active);
  const denied=(
    (pathname.startsWith("/staff/cms")&&!a.content)||
    (pathname==="/staff/payment-methods"&&!a.payments)||
    (["/staff/finance","/staff/promotions"].includes(pathname)&&!a.finance)||
    (["/staff/medicines","/staff/categories"].includes(pathname)&&!a.products)||
    (["/staff/inventory","/staff/sale","/staff/purchase","/staff/clinical-safety","/staff/purchase-orders"].includes(pathname)&&!a.pharmacy)||
    (pathname==="/staff/deliveries"&&user.role!=="COURIER"&&!a.dispatch&&!a.settle)||
    (["/staff/users","/staff/settings","/staff/medicines/import"].includes(pathname)&&!admin)
  );
  const notice=active==="/staff/finance"||pathname==="/staff/payment-methods"?
    t("Finance requires a designated administrator for the branch. Payment settings require coverage of all active branches.","امور مالی به مدیر مالی شعبه نیاز دارد. برای تنظیمات پرداخت، دسترسی مالی همه شعبه‌های فعال ضروری است.","مالي چارې د څانګې مالي مدیر غواړي. د تادیاتو امستنې د ټولو فعالو څانګو لاسرسی غواړي."):
    pathname==="/staff/deliveries"?t("Assign dispatch or cash handover for this branch.","مسؤول ارسال یا تسویۀ شعبه را تعیین کنید.","د سپارلو یا تصفیې دنده وټاکئ."):
    t("A pharmacist assigned to an active branch can receive and dispense stock.","فارمسست تعیین‌شده در شعبۀ فعال می‌تواند خرید و فروش را ثبت کند.","د فعالې څانګې ټاکل شوی درمل جوړونکی پېر او پلور ثبتولی شي.");
  const selected=groups.find(group=>group.items[0][0].startsWith("/staff/cms/")===pathname.startsWith("/staff/cms/"))||groups[0];
  const navigation=<>
    <div className="ops-brand">
      <Image src="/branding/brand-bag-mark.png" width={46} height={46} alt="" priority/>
      <div><strong>{t("Darmalton","درملتون","درملتون")}</strong><small>{role}</small></div>
    </div>
    {groups.length>0&&<div className="desk-switch" aria-label={menu}>
      {groups.map(group=><Link prefetch={false} key={group.label[0]} href={group.items[0][0]}
        aria-current={selected===group?"true":undefined}>{t(...group.label)}</Link>)}
    </div>}
    <nav aria-label={menu}><section>{selected?.items.map(([href,label,icon])=>
      <Link key={href} href={href} aria-current={href===active?"page":undefined}
        onClick={()=>drawer.current?.close()} prefetch={false}>
        <StaffIcon name={icon}/>{t(...label)}</Link>)}</section></nav>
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
        <details className="desk-account" ref={accountMenu}>
          <summary><span>{(user.first_name||role).slice(0,1)}</span><bdi>{user.first_name||role}</bdi><i aria-hidden>⌄</i></summary>
          <div className="desk-pop" onClick={e=>{if((e.target as Element).closest("a")&&accountMenu.current)accountMenu.current.open=false;}}>
            {user.role!=="COURIER"&&<Link href="/staff/account"><StaffIcon name="account"/>{t("My account","حساب من","زما حساب")}</Link>}
            {admin&&<>
              <Link href="/staff/users"><StaffIcon name="account"/>{t("Employees","مدیریت کارمندان","کارکوونکي")}</Link>
              <Link href="/staff/users?access=1"><StaffIcon name="shield"/>{t("Access & permissions","دسترسی و صلاحیت‌ها","لاسرسی او اجازې")}</Link>
              <Link href="/staff/settings"><StaffIcon name="settings"/>{t("Pharmacy settings","تنظیمات دواخانه","د درملتون امستنې")}</Link>
              <Link href="/staff/settings#delivery"><StaffIcon name="truck"/>{t("Delivery settings","تنظیمات تحویل","د سپارلو امستنې")}</Link>
              {a.payments&&<Link href="/staff/payment-methods"><StaffIcon name="card"/>{t("Payment settings","تنظیمات پرداخت","د تادیې امستنې")}</Link>}
            </>}
            <div className="ops-controls">{controls}</div>
            {user.role!=="COURIER"&&<Link href="/staff/account#security"><StaffIcon name="shield"/>{t("Account security","امنیت حساب","د حساب خوندیتوب")}</Link>}
            <button type="button" onClick={logout}><StaffIcon name="logout"/>{exit}</button>
          </div>
        </details>
      </header>
      {logoutError&&<p role="alert">{t("Could not sign out. Try again.","خروج ممکن نشد. دوباره کوشش کنید.","وتل ناکام شول. بیا هڅه وکړئ.")}</p>}
      <div id="ops-content" tabIndex={-1}>{denied?<section className="ops-page"><h1>{current?t(...current[1]):role}</h1>
        <div className="ops-box"><h2>{t("Branch access","دسترسی شعبه","د څانګې لاسرسی")}</h2><p>{notice}</p>
        {a.manager&&<Link className="ops-btn primary" href="/staff/users?access=1">{t("Manage assignments","تعیین وظایف کارمندان","دندې اداره کړئ")}</Link>}</div></section>:children}</div>
    </div>
  </div></Profile.Provider>;
}
