"use client";

import { useEffect, useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { formatNumber } from "@/lib/locale";
import { useLocale } from "./LocaleProvider";
import styles from "./ApplicationState.module.css";

export function CatalogueRetry({ retryAfter = 0 }: { retryAfter?: number }) {
  const { locale, t } = useLocale();
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const [seconds, setSeconds] = useState(retryAfter);
  useEffect(() => {
    if (pending) return;
    setSeconds(retryAfter);
    if (!retryAfter) return;
    const deadline = Date.now() + retryAfter * 1000;
    const timer = window.setInterval(() => {
      const left = Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
      setSeconds(left);
      if (!left) window.clearInterval(timer);
    }, 1000);
    return () => window.clearInterval(timer);
  }, [pending, retryAfter]);

  return <section className={`page-section narrow ${styles.page}`}>
    <div className={styles.panel} role="alert">
      <h1>{t("unavailable")}</h1>
      <p>{t("catalogueUnavailable")}</p>
      {/* A client boundary reset alone replays the previous failed Server Component. */}
      <button type="button" disabled={pending || seconds > 0}
        onClick={() => startTransition(() => router.refresh())}>
        {pending ? t("loading") : seconds > 0
          ? t("retrySeconds").replace("{n}", formatNumber(seconds, locale))
          : t("retry")}
      </button>
    </div>
  </section>;
}
