"use client";

import { isOrderingOpen } from "@/lib/storefront-policy";
import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { useRouter, useSearchParams } from "next/navigation";

import { AccountShell } from "./AccountShell";
import { PrescriptionPacks } from "./PrescriptionPacks";
import { useLocale } from "./LocaleProvider";
import { State } from "./StoreUI";
import { ApiError, apiFetch } from "@/lib/api";
import { accountError } from "@/lib/account-feedback";
import { loginPath } from "@/lib/auth-navigation";
import { approvedCartAction, prescriptionPath } from "@/lib/prescription-selection";
import { prescriptionNote, prescriptionStatus } from "@/lib/status";
import { formatDateTime } from "@/lib/locale";
import type { Prescription } from "@/lib/types";

export function PrescriptionDetail({ id }: { id: string }) {
  const { locale, t } = useLocale();
  const router = useRouter();
  const medicineId = useSearchParams().get("medicineId");
  const returnPath = prescriptionPath(`/account/prescriptions/${id}`, medicineId);
  const [item, setItem] = useState<Prescription | null>(null);
  const [response, setResponse] = useState("");
  const [error, setError] = useState("");

  const load = useCallback(async () => {
    try {
      setItem(await apiFetch<Prescription>(`prescriptions/${id}/`));
      setError("");
    } catch (caught) {
      if (caught instanceof ApiError && caught.status === 401) {
        router.replace(loginPath(returnPath));
        return;
      }
      setError(accountError(caught, locale, t("connection")));
    }
  }, [id, locale, returnPath, router, t]);

  useEffect(() => {
    void load();
  }, [load]);

  async function respond() {
    if (!isOrderingOpen()) return;
    try {
      await apiFetch(`prescriptions/${id}/respond/`, {
        method: "POST",
        body: JSON.stringify({ response })
      });
      setResponse("");
      await load();
    } catch (caught) {
      setError(accountError(caught, locale, t("connection")));
    }
  }

  async function addApproved() {
    const action = item && approvedCartAction(item, medicineId);
    if (!isOrderingOpen() || !action) return;
    try {
      await apiFetch(action.path, {
        method: "POST",
        body: JSON.stringify(action.body)
      });
      router.push("/cart");
    } catch (caught) {
      if (caught instanceof ApiError && caught.status === 401) {
        router.replace(loginPath(returnPath));
        return;
      }
      setError(accountError(caught, locale, t("connection")));
    }
  }

  return (
    <section className="page-section">
      <AccountShell>
        {error && <State kind="error" title="unavailable" body="connection" retry={() => void load()} />}
        {!item && !error && <p className="loading">{t("loading")}</p>}
        {item && (
          <div className="record-list">
            <header className="section-heading">
              <div>
                <p className="eyebrow">{t("rxList")}</p>
                <h1>{item.patient_name || t("rx")}</h1>
              </div>
              <span className="status">{prescriptionStatus(item.authorization_status || item.status, locale)}</span>
            </header>
            <div className="panel">
              <div className="summary-row">
                <span>{t("date")}</span>
                <time>{formatDateTime(item.created_at, locale)}</time>
              </div>
              <Link
                className="button secondary"
                href={`/api/backend/prescriptions/${item.id}/file/?download=1`}
              >
                {t("file")}
              </Link>
            </div>
            {item.customer_visible_note && <div className="panel"><p>{prescriptionNote(item.customer_visible_note, locale)}</p></div>}
            {isOrderingOpen() && ["REJECTED","EXPIRED"].includes(item.authorization_status || item.status) &&
              <Link className="button" href={prescriptionPath("/prescriptions/upload", medicineId)}>{t("resubmitRx")}</Link>}
            {item.clarification_request && (
              <div className="panel">
                <h2>{t("response")}</h2>
                <p>{item.clarification_request}</p>
                {isOrderingOpen() && item.can_respond && (
                  <div className="actions">
                    <input aria-label={t("response")} value={response} onChange={(event) => setResponse(event.target.value)} />
                    <button disabled={!response.trim()} onClick={() => void respond()}>
                      {t("send")}
                    </button>
                  </div>
                )}
              </div>
            )}
            {item.authorized_medicines.length > 0 && (
              <div className="panel">
                <h2>{t("authorized")}</h2>
                <PrescriptionPacks item={item} locale={locale}/>
                {isOrderingOpen() && approvedCartAction(item, medicineId) && (
                  <button onClick={() => void addApproved()}>{t(medicineId === null ? "addBundle" : "add")}</button>
                )}
              </div>
            )}
          </div>
        )}
      </AccountShell>
    </section>
  );
}
