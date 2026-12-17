"use client";

import Link from "next/link";
import { CareIcon } from "@/components/design/CareIcon";
import { useLocale } from "@/components/LocaleProvider";
import { words } from "@/lib/design-copy";

/** Direct links stay useful when the pharmacy is only publishing its catalogue. */
export function OrderingUnavailable({ prescription = false }: { prescription?: boolean }) {
  const { locale, t } = useLocale();
  return (
    <section className="ps-flow ps-empty">
      <CareIcon name={prescription ? "rx" : "cart"} size={58} />
      <h1>
        {prescription
          ? words(locale, "Prescription uploads are currently unavailable", "ارسال نسخه فعلاً ممکن نیست", "اوس د نسخې لېږل ممکن نه دي")
          : words(locale, "Ordering is currently unavailable", "ثبت سفارش فعلاً ممکن نیست", "اوس د فرمایش ثبتول ممکن نه دي")}
      </h1>
      <Link className="button" href="/shop">{t("shop")}</Link>
    </section>
  );
}
