"use client";

import { useEffect, useState } from "react";
import { isOrderingOpen } from "@/lib/storefront-policy";
import { words } from "@/lib/design-copy";
import { MedicineQuantity } from "./MedicineQuantity";
import { useRouter } from "next/navigation";
import { useAuthenticated } from "./AuthStateProvider";
import { useLocale } from "./LocaleProvider";
import { AddToCart } from "./AddToCart";
import { apiFetch } from "@/lib/api";
import { checkoutError } from "@/lib/checkout-feedback";
import { formatDateTime, formatNumber } from "@/lib/locale";
import { approvedCartAction } from "@/lib/prescription-selection";
import { onlineStockBlock, purchaseMode } from "@/lib/storefront";
import type { Medicine, PageResult, Prescription } from "@/lib/types";

export function ProductPurchase({ medicine }: { medicine: Medicine }) {
  const { t,locale } = useLocale();
  const authenticated = useAuthenticated();
  const router = useRouter();
  const mode = purchaseMode(medicine);
  const check = isOrderingOpen() && authenticated && mode === "prescription";
  const [quantity, setQuantity] = useState(1);
  const [prescription, setPrescription] = useState<Prescription | null>(null);
  const [loading, setLoading] = useState(check);
  const [error, setError] = useState("");
  const [attempt, setAttempt] = useState(0);
  const [adding, setAdding] = useState(false);

  useEffect(() => {
    setPrescription(null);
    setError("");
    setLoading(check);
    if (!check) return;
    const controller = new AbortController();
    apiFetch<PageResult<Prescription>>(`prescriptions/?medicine_id=${encodeURIComponent(medicine.id)}`, { signal: controller.signal })
      .then(page => {
        if (!controller.signal.aborted) setPrescription(page.results.find(rx => rx.status === "APPROVED" && approvedCartAction(rx, medicine.id)) || null);
      }).catch(caught => { if (!controller.signal.aborted) setError(checkoutError(caught, locale, t("connection"))); })
      .finally(()=> { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [check, medicine.id, attempt, locale, t]);

  async function reviewCart() {
    const action = prescription && approvedCartAction(prescription, medicine.id);
    if (!isOrderingOpen() || !action || adding || !medicine.in_stock || !(Number(medicine.price) > 0)) return;
    setAdding(true);
    try {
      await apiFetch(action.path,{method:"POST",body:JSON.stringify(action.body)});
      router.push("/cart");
    } catch (caught) {
      setError(checkoutError(caught,locale,t("connection")));
      setAdding(false);
    }
  }

  if (!isOrderingOpen()) return <p>{words(locale, "Online ordering is currently unavailable.",
    "سفارش آنلاین فعلاً امکان ندارد.", "اوس مهال آنلاین فرمایش نه شي ثبتېدای.")}</p>;
  if (loading) return <p role="status">{t("checkRx")}</p>;
  if (error) return <div role="alert"><p>{error}</p><button className="secondary" onClick={()=>setAttempt(n=>n+1)}>{t("retry")}</button></div>;
  if (prescription && check) {
    const authorized = prescription.authorized_medicines.find(row=>row.medicine_id===medicine.id)!;
    return <div className="pack-purchase"><strong>{t("approvedRx")}</strong>
      <p>{t("allowedQty")} · {formatNumber(authorized.max_quantity,locale)}
        {authorized.remaining_quantity !== undefined && <> / {t("remainingQty")} · {formatNumber(authorized.remaining_quantity,locale)}</>}
        {prescription.expires_at && <><br/>{t("expires")} · {formatDateTime(prescription.expires_at,locale)}</>}</p>
      <button className="primary wide" disabled={adding || !medicine.in_stock || !(Number(medicine.price) > 0)} onClick={reviewCart}>{t(!medicine.in_stock ? onlineStockBlock(medicine) : !(Number(medicine.price) > 0) ? "noPrice" : "reviewCart")}</button></div>;
  }
  return <div className="pack-purchase">
    {mode==="review" && <p>{t("clearance")}</p>}
    {mode==="prescription" && <p>{t("requiresRx")}</p>}
    {mode==="standard" && medicine.in_stock && Number(medicine.price) > 0 &&
      <MedicineQuantity value={quantity} onChange={setQuantity} maximum={medicine.available_quantity}/>}
    <AddToCart medicine={medicine} quantity={quantity}/>
  </div>;
}
