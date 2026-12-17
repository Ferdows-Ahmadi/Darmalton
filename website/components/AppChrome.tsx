"use client";

// Persian Shop layout/header and footer adapted to the existing session providers.
import Link from "next/link";
import { usePathname } from "next/navigation";
import { Suspense, useEffect, useState } from "react";
import type { Locale, TextKey } from "@/lib/locale";
import type { PublicAnnouncement } from "@/lib/types";
import { isCustomerRoute } from "@/lib/customer-navigation";
import { Header, Wordmark } from "./Header";
import { LocaleProvider, useLocale } from "./LocaleProvider";
import { PublicAnnouncements } from "./PublicAnnouncements";
import { AuthStateProvider } from "./AuthStateProvider";
import { FavoritesProvider } from "./FavoritesProvider";

type Props = {
  locale: Locale;
  authenticated: boolean;
  owner: string | null;
  demo: boolean;
  hasHealthContent: boolean;
  globalAnnouncements: PublicAnnouncement[];
  initialDark: boolean;
  children: React.ReactNode;
};

function CustomerChrome({
  authenticated,
  owner,
  demo,
  hasHealthContent,
  children,
  globalAnnouncements,
  initialDark,
}: Props) {
  const { t, locale } = useLocale();
  const [dark, setDark] = useState(initialDark);
  const [offline, setOffline] = useState(false);
  useEffect(() => {
    const update = () => setOffline(!navigator.onLine);
    update();
    window.addEventListener("online", update);
    window.addEventListener("offline", update);
    return () => {
      window.removeEventListener("online", update);
      window.removeEventListener("offline", update);
    };
  }, []);
  function toggle() {
    document.cookie =
      "darmalton_theme=" +
      (dark ? "light" : "dark") +
      "; Path=/; Max-Age=31536000; SameSite=Lax";
    setDark(!dark);
  }
  const footer: [TextKey, [string, TextKey][]][] = [
    [
      "shop",
      [
        ["/shop", "shop"],
        ["/categories", "categories"],
        ["/manufacturers", "manufacturers"],
        ["/favorites", "favorites"],
      ],
    ],
    [
      "help",
      [
        ["/prescription-help", "rxHelp"],
        ["/help", "help"],
        ["/faq", "faq"],
        ["/contact", "contact"],
      ],
    ],
    [
      "about",
      [
        ["/about", "about"],
        ["/privacy", "privacy"],
        ["/terms", "terms"],
        ["/delivery-policy", "delivery"],
        ["/returns", "returns"],
      ],
    ],
  ];
  return (
    <AuthStateProvider authenticated={authenticated} owner={owner} demo={demo}>
      <FavoritesProvider owner={owner} authenticated={authenticated}>
        <div className="ps-store" data-theme={dark ? "dark" : "light"}>
          <a className="skip-link" href="#main">
            {locale === "en"
              ? "Skip to content"
              : locale === "ps-AF"
                ? "اصلي برخې ته تلل"
                : "رفتن به محتوای صفحه"}
          </a>
          {demo && <aside className="customer-demo">{t("demoLabel")}</aside>}
          <Header
            authenticated={authenticated}
            hasHealthContent={hasHealthContent}
            dark={dark}
            onTheme={toggle}
          />
          {offline && (
            <p className="offline" role="status">
              {t("offline")}
            </p>
          )}
          <PublicAnnouncements
            locale={locale}
            announcements={globalAnnouncements}
          />
          <main id="main">
            {/* Keep a stable boundary outside the router while its error module loads. */}
            <Suspense fallback={null}>{children}</Suspense>
          </main>
          <footer className="ps-footer">
            <div className="ps-width">
              <div className="ps-footer-links">
                <div>
                  <Wordmark locale={locale} />
                  <p>{t("footer")}</p>
                  <Link href="/app">
                    {locale === "en"
                      ? "Mobile app"
                      : locale === "ps-AF"
                        ? "موبایل اپ"
                        : "اپلیکیشن موبایل"}{" "}
                    {locale === "en" ? "→" : "←"}
                  </Link>
                </div>
                {footer.map(([title, group]) => (
                  <nav aria-label={t(title)} key={title}>
                    <strong>{t(title)}</strong>
                    {group.map(([href, label]) => (
                      <Link href={href} key={href}>
                        {label === "rxHelp"
                          ? locale === "en"
                            ? "Prescription guide"
                            : locale === "ps-AF"
                              ? "د نسخې لارښود"
                              : "راهنمای نسخه"
                          : t(label)}
                      </Link>
                    ))}
                  </nav>
                ))}
              </div>
              <div className="ps-legal" dir="ltr">
                © {new Date().getFullYear()} Darmalton
              </div>
            </div>
          </footer>
        </div>
      </FavoritesProvider>
    </AuthStateProvider>
  );
}

export function AppChrome(props: Props) {
  const path = usePathname();
  return (
    <LocaleProvider key={props.locale} locale={props.locale}>
      {isCustomerRoute(path) ? (
        <CustomerChrome {...props} />
      ) : (
        <main className="staff-root">
          <Suspense fallback={null}>{props.children}</Suspense>
        </main>
      )}
    </LocaleProvider>
  );
}
