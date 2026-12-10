"use client";

import { useLocale } from "./LocaleProvider";
import { useState } from "react";
import { useRouter } from "next/navigation";

import { ApiError, apiFetch } from "@/lib/api";
import { addGuestCartItem } from "@/lib/guest-cart";
import { checkoutError } from "@/lib/checkout-feedback";
import type { CartItem, Medicine } from "@/lib/types";

import { purchaseMode } from "@/lib/storefront";

export function AddToCart({ medicine, quantity = 1, openDetailsForPrescription = false }: { medicine: Medicine; quantity?: number; openDetailsForPrescription?: boolean }) {
  const {t,locale}=useLocale();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const router = useRouter();
  const mode = purchaseMode(medicine);
  const disabled = mode === "review" || !medicine.in_stock || medicine.price === null;

  async function add() {
    if (disabled || busy) return;
    if (mode === "prescription") {
      router.push(openDetailsForPrescription ? `/medicines/${medicine.id}` : `/prescriptions/upload?medicineId=${encodeURIComponent(medicine.id)}`);
      return;
    }
    setBusy(true);
    setMessage("");
    try {
      await apiFetch<CartItem>("cart/items/", {
        method: "POST",
        body: JSON.stringify({ medicine_id: medicine.id, quantity })
      });
      router.push("/cart");
    } catch (error) {
      if (error instanceof ApiError && error.status === 401) {
        addGuestCartItem(medicine, quantity);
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

  return (
    <div>
      <button
        className="primary wide"
        onClick={add}
        disabled={disabled || busy}
      >
        {busy
          ? t("adding")
          : mode === "review" ? t("pendingReview")
          : disabled
            ? t(medicine.in_stock ? "noPrice" : "outOfStock")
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
