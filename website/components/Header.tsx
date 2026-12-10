"use client";
import Image from "next/image";
import Link from "next/link";
import {usePathname,useRouter} from "next/navigation";
import {useEffect,useRef} from "react";
import {useLocale} from "./LocaleProvider";
import type {Locale,TextKey} from "@/lib/locale";
import {desktopCustomerSection} from "@/lib/customer-navigation";
import {ProductSearch} from "./ProductSearch";
import {CareIcon} from "./design/CareIcon";
import {CartBadge} from "./design/CartBadge";
const primaryLinks:[string,TextKey][]=[["/","home"],["/shop","shop"],["/categories","categories"],["/favorites","favorites"],["/manufacturers","manufacturers"],["/prescriptions/upload","rx"],["/health","health"],["/app","app"]];
export function Header({authenticated,hasHealthContent}:{authenticated:boolean;hasHealthContent:boolean}){
 const {locale,setLocale,t}=useLocale();const path=usePathname(),router=useRouter(),active=desktopCustomerSection(path);
 const dialog=useRef<HTMLDialogElement>(null),opener=useRef<HTMLButtonElement>(null);
 useEffect(()=>{dialog.current?.close()},[path]);
 function close(){dialog.current?.close();opener.current?.focus()}
 async function logout(){await fetch("/api/auth/logout",{method:"POST"});window.google?.accounts.id.disableAutoSelect();router.push("/");router.refresh()}
 const links=primaryLinks.filter(([href])=>href!=="/health"||hasHealthContent);
 const language=<label className="language-switch"><span className="sr-only">{t("language")}</span><select aria-label={t("language")} value={locale} onChange={e=>setLocale(e.target.value as Locale)}><option value="en">English</option><option value="fa-AF">دری</option><option value="ps-AF">پښتو</option></select></label>;
 return <header className="store-header"><div className="header-main wrap">
 <button type="button" ref={opener} className="icon-button menu-toggle" aria-label={t("menu")} onClick={()=>dialog.current?.showModal()}><CareIcon name="menu" size={19}/></button>
 <Link className="brand" href="/" aria-label={t("home")}><Image src="/brand/darmalton-logo.png" width={160} height={64} alt={locale==="en"?"Darmalton":"درملتون"} priority sizes="120px"/></Link>
 {path!=="/"&&<ProductSearch/>}
 <div className="care-header-tools">{language}<Link className="header-action" href="/notifications" aria-label={t("notifications")}><CareIcon name="bell"/></Link>
 <Link className="header-action" href={authenticated?"/account":"/login"} aria-label={t(authenticated?"account":"login")}><CareIcon name="account"/></Link>
 <Link className="header-action" href="/cart" aria-label={t("cart")}><CareIcon name="cart"/><CartBadge authenticated={authenticated}/></Link></div></div>
 <nav className="header-nav wrap" aria-label={t("menu")}>{links.map(([href,key])=><Link key={href} href={href} aria-current={active===href?"page":undefined}>{t(key)}</Link>)}</nav>
 <dialog ref={dialog} className="nav-drawer" onClick={e=>{if(e.target===dialog.current)close()}} onClose={()=>opener.current?.focus()}><div className="drawer-content"><div className="section-heading"><strong>{t("menu")}</strong><button className="secondary" onClick={close}>{t("close")}</button></div>{language}<nav>{links.map(([href,key])=><Link onClick={close} key={href} href={href} aria-current={active===href?"page":undefined}>{t(key)}</Link>)}{authenticated&&<button onClick={logout}>{t("logout")}</button>}</nav></div></dialog></header>;
}
