"use client";

import Link from "next/link";
import { useParams, useSearchParams } from "next/navigation";
import { prescriptionPath } from "@/lib/prescription-selection";

import { useLocale } from "@/components/LocaleProvider";
import { AccountShell } from "@/components/AccountShell";

export default function PrescriptionSuccessPage() {
  const { id } = useParams<{ id: string }>();
  const medicineId = useSearchParams().get("medicineId");
  const { t } = useLocale();
  const content = (
      <div className="state success-state">
        <span className="state-symbol" aria-hidden="true">✓</span>
        <h1>{t("rxSuccess")}</h1>
        <p>{t("rxPrivate")}</p>
        <Link className="button" href={prescriptionPath(`/account/prescriptions/${id}`, medicineId)}>
          {t("view")}
        </Link>
      </div>
  );
  return <section className="page-section narrow">{<AccountShell>{content}</AccountShell>}</section>;
}
