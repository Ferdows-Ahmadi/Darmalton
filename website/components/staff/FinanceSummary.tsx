"use client";
import Link from "next/link";
import { useLocale } from "@/components/LocaleProvider";
import { formatMoney } from "@/lib/locale";
import { financialLabels, moneyKnown, type FinancialKey, type FinancialSummary } from "@/lib/staff-finance";
import { useStaffText } from "./worklist";

export function FinanceSummary({data, compact}: {data: FinancialSummary; compact?: boolean}) {
  const t = useStaffText();
  const {locale} = useLocale();
  const keys = Object.keys(financialLabels) as FinancialKey[];
  return <>
    <dl className="ops-totals">
      {keys.slice(0, compact ? 4 : undefined).map(key => {
        const value = data[key];
        const [en,fa,ps] = financialLabels[key];
        return <div key={key}><dt>{t(en,fa,ps)}</dt><dd>
          {moneyKnown(value) ? <bdi>{formatMoney(value, locale)}</bdi> :
            <small>{t("Incomplete data", "اطلاعات ناکافی", "نیمګړي معلومات")}</small>}
        </dd></div>;
      })}
    </dl>
    {compact && <Link className="ops-link" href="/staff/finance">{t("Open finances", "مشاهده امور مالی", "مالي چارې وګورئ")}</Link>}
  </>;
}
