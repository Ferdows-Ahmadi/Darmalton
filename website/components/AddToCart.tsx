"use client";

import { useLocale } from "./LocaleProvider";
import { useState } from "react";
import { useRouter } from "next/navigation";
import Link from "next/link";
import { isOrderingOpen } from "@/lib/storefront-policy";
import { MedicineQuantity } from "./MedicineQuantity";
import styles from "./MedicineCard.module.css";

import { ApiError, apiFetch } from "@/lib/api";
import { addGuestCartItem } from "@/lib/guest-cart";
import { checkoutError } from "@/lib/checkout-feedback";
import type { CartItem, Medicine } from "@/lib/types";

import { onlineStockBlock, purchaseMode } from "@/lib/storefront";

export function AddToCart({ medicine, quantity = 1, openDetailsForPrescription = false }: { medicine: Medicine; quantity?: number; openDetailsForPrescription?: boolean }) {
  const {t,locale}=useLocale();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const router = useRouter();
  const mode = purchaseMode(medicine);
  const [cardQuantity, setCardQuantity] = useState(1);
  const compact = openDetailsForPrescription;
  const disabled = !isOrderingOpen() || mode === "review" || !medicine.in_stock || !(Number(medicine.price) > 0);
  const chooseQuantity = compact && !disabled && mode === "standard";
  const amount = chooseQuantity ? Math.min(cardQuantity, medicine.available_quantity) : quantity;

  async function add() {
    if (disabled || busy || !(amount > 0) || amount > medicine.available_quantity) return;
    if (mode === "prescription") {
      router.push(openDetailsForPrescription ? `/medicines/${medicine.id}` : `/prescriptions/upload?medicineId=${encodeURIComponent(medicine.id)}`);
      return;
    }
    setBusy(true);
    setMessage("");
    try {
      await apiFetch<CartItem>("cart/items/", {
        method: "POST",
        body: JSON.stringify({ medicine_id: medicine.id, quantity: amount })
      });
      router.push("/cart");
    } catch (error) {
      if (error instanceof ApiError && error.status === 401) {
        addGuestCartItem(medicine, amount);
        router.push("/cart");
      } else {
        setMessage(
          checkoutError(error, locale, t("connection"))
        );
      }
    } finally {
      setBusy(false);
    }
  }

  if (compact && disabled) {
    return <Link prefetch={false} className={styles.details} href={`/medicines/${medicine.id}`}>{t("details")}</Link>;
  }

  return (
    <div className={styles.add}>
      {chooseQuantity && <MedicineQuantity value={amount} onChange={setCardQuantity}
        maximum={medicine.available_quantity} busy={busy}/>}
      <button
        type="button"
        className={styles.submit}
        onClick={add}
        disabled={disabled || busy}
      >
        {busy
          ? t("adding")
          : mode === "review" ? t("pendingReview")
          : disabled
            ? t(medicine.in_stock ? "noPrice" : onlineStockBlock(medicine))
            : mode === "prescription"
              ? t(openDetailsForPrescription ? "rxOptions" : "rx")
              : t("add")}
      </button>
      {message && (
        <p className="form-error" role="alert">
          {message}
        </p>
      )}
    </div>
  );
}
