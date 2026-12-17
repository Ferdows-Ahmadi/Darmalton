"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

import { useLocale } from "./LocaleProvider";
import type { TextKey } from "@/lib/locale";
import { accountValidation } from "@/lib/account-feedback";
import { CareIcon, type CareIconName } from "./design/CareIcon";
import styles from "./AccountShell.module.css";

const accountLinks: [string, TextKey, CareIconName][] = [
  ["/account", "account", "account"],
  ["/account/profile", "profile", "categories"],
  ["/account/addresses", "addresses", "home"],
  ["/account/orders", "orders", "orders"],
  ["/account/prescriptions", "rxList", "rx"],
  ["/account/notifications", "notifications", "bell"],
  ["/account/support", "support", "support"]
];

export function AccountShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const { t, locale } = useLocale();
  const activePath = pathname.replace(/^\/(orders|notifications|prescriptions)(?=\/|$)/, "/account/$1");

  return (
    <div className={`ps-flow ${styles.shell}`}
      onInvalidCapture={(event) => {
        const field = event.target;
        if (field instanceof HTMLInputElement || field instanceof HTMLTextAreaElement || field instanceof HTMLSelectElement) {
          field.setCustomValidity(accountValidation(field.validity, locale));
        }
      }}
      onInputCapture={(event) => {
        const field = event.target;
        if (field instanceof HTMLInputElement || field instanceof HTMLTextAreaElement || field instanceof HTMLSelectElement) field.setCustomValidity("");
      }}
    >
      <nav className={`account-nav ${styles.navigation}`} aria-label={t("account")}>
        {accountLinks.map(([href, label, icon]) => (
          <Link
            href={href}
            key={href}
            aria-current={activePath === href || (href !== "/account" && activePath.startsWith(`${href}/`)) ? "page" : undefined}
          >
            <CareIcon name={icon} size={18} />
            {t(label)}
          </Link>
        ))}
      </nav>
      <div className={styles.content}>{children}</div>
    </div>
  );
}
