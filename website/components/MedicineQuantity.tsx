"use client";
// Persian Shop quantity selector with Django's currently available quantity as its ceiling.
import { formatNumber } from "@/lib/locale";
import { useLocale } from "./LocaleProvider";
import styles from "./MedicineCard.module.css";

export function MedicineQuantity({ value, onChange, maximum, busy = false }: {
  value: number;
  onChange: (next: number) => void;
  maximum: number;
  busy?: boolean;
}) {
  const { locale, t } = useLocale();
  return <div className={styles.quantity} dir="ltr" role="group" aria-label={t("quantity")}>
    <button type="button" onClick={() => onChange(Math.max(1, value - 1))}
      aria-label={t("minusPack")} disabled={busy || value <= 1}>−</button>
    <output>{formatNumber(value, locale)}</output>
    <button type="button" onClick={() => onChange(Math.min(maximum, value + 1))}
      aria-label={t("plusPack")} disabled={busy || value >= maximum}>+</button>
  </div>;
}
