"use client";

// Adapted from Persian Shop components/layout/header.tsx (MIT).
import Image from "next/image";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { desktopCustomerSection } from "@/lib/customer-navigation";
import type { Locale, TextKey } from "@/lib/locale";
import { useLocale } from "./LocaleProvider";
import { ProductSearch } from "./ProductSearch";
import { CareIcon } from "./design/CareIcon";
import { CartBadge } from "./design/CartBadge";

export function Wordmark({ locale }: { locale: Locale }) {
  return (
    <Link
      className="ps-wordmark"
      href="/"
      aria-label={locale === "en" ? "Darmalton" : "درملتون"}
    >
      <Image
        src="/shop/wordmark.webp"
        width={124}
        height={44}
        alt={locale === "en" ? "Darmalton" : "درملتون"}
        priority
      />
    </Link>
  );
}

export function Header({
  authenticated,
  hasHealthContent,
  dark,
  onTheme,
}: {
  authenticated: boolean;
  hasHealthContent: boolean;
  dark: boolean;
  onTheme: () => void;
}) {
  const { locale, setLocale, t } = useLocale();
  const path = usePathname(),
    router = useRouter(),
    active = desktopCustomerSection(path);
  // Catalogue routes supply a scoped search which preserves filters and sorting.
  const scopedSearch =
    path === "/shop" ||
    /^\/(categories|collections|manufacturers)\/[^/]+$/.test(path);
  const drawer = useRef<HTMLDialogElement>(null);
  const [logoutFailed, setLogoutFailed] = useState(false);
  const profile = useRef<HTMLDetailsElement>(null);
  const en = locale === "en",
    ps = locale === "ps-AF";
  const nav: [string, TextKey][] = [
    ["/", "home"],
    ["/shop", "shop"],
    ["/categories", "categories"],
  ];
  const more: [string, TextKey][] = [
    ["/manufacturers", "manufacturers"],
    ["/favorites", "favorites"],
    ["/orders", "orders"],
    ["/notifications", "notifications"],
    ["/help", "help"],
  ];
  if (hasHealthContent) more.push(["/health", "health"]);
  useEffect(() => {
    drawer.current?.close();
    if (profile.current) profile.current.open = false;
    function outside(e: PointerEvent) {
      if (profile.current && !profile.current.contains(e.target as Node))
        profile.current.open = false;
    }
    function dismiss(e: KeyboardEvent) {
      if (e.key === "Escape" && profile.current?.open) {
        profile.current.open = false;
        profile.current.querySelector("summary")?.focus();
      }
    }
    document.addEventListener("pointerdown", outside);
    document.addEventListener("keydown", dismiss);
    return () => {
      document.removeEventListener("pointerdown", outside);
      document.removeEventListener("keydown", dismiss);
    };
  }, [path]);
  async function logout() {
    setLogoutFailed(false);
    const response = await fetch("/api/auth/logout", { method: "POST" }).catch(() => null);
    if (!response?.ok) {
      drawer.current?.close();
      if (profile.current) profile.current.open = false;
      setLogoutFailed(true);
      return;
    }
    window.google?.accounts.id.disableAutoSelect();
    drawer.current?.close();
    if (profile.current) profile.current.open = false;
    router.push("/");
    router.refresh();
  }
  const label = dark
    ? en
      ? "Light mode"
      : ps
        ? "روښانه بڼه"
        : "حالت روشن"
    : en
      ? "Dark mode"
      : ps
        ? "تیاره بڼه"
        : "حالت تاریک";
  const link = ([href, key]: [string, TextKey]) => (
    <Link
      href={href}
      key={href}
      aria-current={active === href ? "page" : undefined}
      onClick={() => drawer.current?.close()}
    >
      {t(key)}
    </Link>
  );
  return (
    <header className="ps-header">
      <div className="ps-width ps-toolbar">
        <button
          className="ps-tool ps-hamburger"
          type="button"
          onClick={() => drawer.current?.showModal()}
          aria-label={t("menu")}
        >
          <CareIcon name="menu" />
        </button>
        <Wordmark locale={locale} />
        <nav aria-label={t("menu")} className="ps-primary">
          {nav.map(link)}
        </nav>
        {!scopedSearch && <ProductSearch />}
        <div className="ps-tools">
          <label className="ps-language">
            <select
              value={locale}
              aria-label={t("language")}
              onChange={(e) => setLocale(e.target.value as Locale)}
            >
              <option value="fa-AF">دری</option>
              <option value="ps-AF">پښتو</option>
              <option value="en">English</option>
            </select>
            <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true">
              <path
                d="M2 4l4 4 4-4"
                stroke="currentColor"
                strokeWidth="1.5"
                fill="none"
              />
            </svg>
          </label>
          <button
            type="button"
            className="ps-tool"
            aria-label={label}
            title={label}
            onClick={onTheme}
          >
            <svg
              width="21"
              height="21"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.75"
              strokeLinecap="round"
              strokeLinejoin="round"
              aria-hidden="true"
            >
              {dark ? (
                <>
                  <circle cx="12" cy="12" r="4" />
                  <path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5" />
                </>
              ) : (
                <path d="M20.8 14.4A9 9 0 019.6 3.2a9 9 0 1011.2 11.2Z" />
              )}
            </svg>
          </button>
          <Link
            href="/favorites"
            className="ps-tool ps-saved"
            aria-label={t("favorites")}
          >
            <CareIcon name="heart" />
          </Link>
          <Link href="/cart" className="ps-tool" aria-label={t("cart")}>
            <CareIcon name="cart" />
            <CartBadge authenticated={authenticated} />
          </Link>
          {authenticated ? (
            <details ref={profile} className="ps-profile">
              <summary className="ps-tool" aria-label={t("account")}>
                <CareIcon name="account" />
              </summary>
              <div>
                {(
                  [
                    ["/account", "account"],
                    ["/orders", "orders"],
                    ["/notifications", "notifications"],
                  ] as [string, TextKey][]
                ).map(link)}
                <button type="button" onClick={logout}>
                  {t("logout")}
                </button>
              </div>
            </details>
          ) : (
            <Link className="ps-signin" href="/login" aria-label={t("login")}>
              <CareIcon name="account" size={19} />
              <span>{t("login")}</span>
            </Link>
          )}
        </div>
      </div>
      <dialog
        className="ps-drawer"
        ref={drawer}
        aria-label={t("menu")}
        onClick={(e) => {
          if (e.target === drawer.current) drawer.current.close();
        }}
      >
        <div>
          <div>
            <Wordmark locale={locale} />
            <button
              className="ps-tool"
              type="button"
              aria-label={t("close")}
              onClick={() => drawer.current?.close()}
            >
              ×
            </button>
          </div>
          <nav>
            {[...nav, ...more].map(link)}
            <Link href="/app" onClick={() => drawer.current?.close()}>
              {en ? "Mobile app" : ps ? "موبایل اپ" : "اپلیکیشن موبایل"}
            </Link>
          </nav>
          {authenticated ? (
            <button type="button" onClick={logout}>
              {t("logout")}
            </button>
          ) : (
            <Link href="/login">{t("login")}</Link>
          )}
        </div>
      </dialog>
      {logoutFailed && <p className="ps-width" role="alert">{t("connection")}</p>}
    </header>
  );
}
