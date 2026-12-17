"use client";

import { useEffect, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { apiFetch, ApiError } from "@/lib/api";
import type { PageResult } from "@/lib/types";

export function useStaffText() {
  const { locale } = useLocale();
  return (en: string, fa: string, ps: string) => locale === "en" ? en : locale === "ps-AF" ? ps : fa;
}

export function useWorklist<T>(path: string, revision: number) {
  const [result, setResult] = useState<{ path: string; revision?: number; data?: T; failed?: boolean }>({ path: "" });
  useEffect(() => {
    if (!path) { setResult({path}); return; }
    const controller = new AbortController();
    apiFetch<T>(path, { signal: controller.signal })
      .then(data => { if (!controller.signal.aborted) setResult({ path, revision, data }); })
      .catch(() => { if (!controller.signal.aborted) setResult({ path, revision, failed: true }); });
    return () => controller.abort();
  }, [path, revision]);
  return result.path === path && result.revision === revision ? result : { path };
}

export function useWorklistActions() {
  const t = useStaffText();
  const [revision, setRevision] = useState(0);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const refresh = () => setRevision(value => value + 1);

  async function submit(path: string, body: Record<string, unknown>) {
    if (busy) return false;
    setBusy(true);
    setMessage("");
    try {
      await apiFetch(path, { method: "POST", body: JSON.stringify(body) });
      setMessage(t("Saved", "ثبت شد", "ثبت شو"));
      refresh();
      return true;
    } catch (error) {
      setMessage(error instanceof ApiError && error.status < 500
        ? t("Check the fields and your assigned duties, then try again.", "معلومات و صلاحیت خود را بررسی کرده، دوباره کوشش کنید.", "معلومات او صلاحیت مو وګورئ او بیا هڅه وکړئ.")
        : t("Connection interrupted. Refresh the list and check the result before retrying.", "ارتباط قطع شد. پیش از کوشش دوباره، فهرست را تازه و نتیجه را بررسی کنید.", "اړیکه پرې شوه. له بیا هڅې مخکې لړلیک تازه او پایله وګورئ."));
      return false;
    } finally {
      setBusy(false);
    }
  }
  return { revision, refresh, busy, message, submit };
}

export function Pages({ page, result, change }: {
  page: number; result?: PageResult<unknown>; change: (value: number) => void;
}) {
  const t = useStaffText();
  if (!result || (!result.previous && !result.next)) return null;
  return <div className="work-actions">
    <button type="button" disabled={!result.previous} onClick={() => change(page - 1)}>{t("Previous", "قبلی", "مخکینی")}</button>
    <span>{page}</span>
    <button type="button" disabled={!result.next} onClick={() => change(page + 1)}>{t("Next", "بعدی", "بل")}</button>
  </div>;
}
