"use client";

import { words } from "@/lib/design-copy";
import Link from "next/link";
import { customerText } from "@/lib/customer-copy";
import { useCallback, useEffect, useState } from "react";

import { ApiError, apiFetch } from "@/lib/api";
import { loginPath } from "@/lib/auth-navigation";
import { checkoutError } from "@/lib/checkout-feedback";
import {
  guestCart,
  removeGuestCartItem,
  synchronizeGuestCart,
  updateGuestCartItem
} from "@/lib/guest-cart";
import { MedicineMedia } from "@/components/MedicineMedia";
import { useAuthenticated } from "@/components/AuthStateProvider";

import { Toast } from "@/components/Toast";
import { Icon } from "@/components/StoreUI";
import { useLocale } from "@/components/LocaleProvider";
import { formatDateTime, formatMoney, formatNumber, localizeDigits, productName, productPackCount } from "@/lib/locale";
import { retailPack } from "@/lib/storefront";
import { prescriptionStatus } from "@/lib/status";
import { RecentMedicines } from "@/components/RecentMedicines";
import type { Cart } from "@/lib/types";
import styles from "./cart.module.css";

export default function CartPage() {
  const authenticated = useAuthenticated();
  const [cart, setCart] = useState<Cart | null>(null);
  const [error, setError] = useState("");
  const [pendingGuest, setPendingGuest] = useState(false);
  const [syncing, setSyncing] = useState(false);
  const [guest, setGuest] = useState(false);

  const { locale, t } = useLocale();
  const copy = locale === "en"
    ? { kicker: "Your selections", count: "items in your cart", server: "Prices and availability come from the pharmacy server.", load: "The cart could not be loaded.", update: "The cart could not be updated.", remove: "The item could not be removed.", choose: "Choose an available product.", decrease: "Decrease quantity", increase: "Increase quantity" }
    : locale === "fa-AF"
      ? { kicker: "انتخاب‌های شما", count: "قلم محصول در سبد شما", server: "قیمت و موجودی سبد از سرور داروخانه خوانده می‌شود.", load: "سبد خرید بار نشد.", update: "سبد خرید به‌روز نشد.", remove: "محصول حذف نشد.", choose: "یک محصول موجود را انتخاب کنید.", decrease: "کاهش تعداد", increase: "افزایش تعداد" }
      : { kicker: "ستاسو ټاکنې", count: "توکي ستاسو په ټوکرۍ کې", server: "بیه او موجودي د درملتون له سرور څخه راځي.", load: "ټوکرۍ پورته نه شوه.", update: "ټوکرۍ تازه نه شوه.", remove: "توکی لرې نه شو.", choose: "یو موجود توکی وټاکئ.", decrease: "شمېر کمول", increase: "شمېر زیاتول" };

  const load = useCallback(async function load() {
    if (!authenticated) {
      setGuest(true);
      setCart(guestCart());
      setError("");
      return;
    }
    try {
      setCart(await apiFetch<Cart>("cart/"));
      setGuest(false);
      setPendingGuest(guestCart().items.length > 0);
      setError("");
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        setGuest(true);
        setCart(guestCart());
        setError("");
      } else {
        setError(checkoutError(err, locale, copy.load));
      }
    }
  }, [authenticated, copy.load, locale]);

  useEffect(() => {
    void load();
  }, [load]);



  async function retryGuestCart() {
    setSyncing(true);
    try {
      await synchronizeGuestCart();
      await load();
    } catch (caught) {
      await load();
      setError(checkoutError(caught, locale, copy.update));
    } finally {
      setSyncing(false);
    }
  }

  async function update(id: string, quantity: number) {
    if (quantity < 1) return;
    if (guest) {
      updateGuestCartItem(id.replace(/^guest:/, ""), quantity);
      setCart(guestCart());
      return;
    }
    try {
      await apiFetch(`cart/items/${id}/`, {
        method: "PATCH",
        body: JSON.stringify({ quantity })
      });
      await load();
    } catch (err) {
      setError(checkoutError(err, locale, copy.update));
    }
  }

  async function remove(id: string) {
    if (guest) {
      removeGuestCartItem(id.replace(/^guest:/, ""));
      setCart(guestCart());
      return;
    }
    try {
      await apiFetch(`cart/items/${id}/`, { method: "DELETE" });
      await load();
    } catch (err) {
      setError(checkoutError(err, locale, copy.remove));
    }
  }

  return (
    <section className={`page-section ${styles.cart}`}>
      {<nav className={styles.breadcrumb} aria-label={customerText(locale, "مسیر صفحه")}><Link href="/">{t("home")}</Link><span aria-hidden="true">/</span><span aria-current="page">{t("cart")}</span></nav>}
      <p className="eyebrow">{copy.kicker}</p>
      <h1>{t("cart")}</h1>
      <p className="muted">
        {cart
          ? productPackCount(cart.items.length, cart.item_count, locale)
          : ""}
      </p>
      {guest && (
        <p className="guest-cart-note">
          {t("guestCart")}
        </p>
      )}
      {authenticated && pendingGuest && <div className="guest-cart-note">
        <p>{locale === "en" ? "Some items on this device still need to be added to your cart." : locale === "fa-AF" ? "چند قلم از خریدهای مهمان هنوز به سبد حسابتان اضافه نشده است." : "د دې وسیلې ځینې توکي لا ستاسو د حساب ټوکرۍ ته نه دي زیات شوي."}</p>
        <button type="button" onClick={retryGuestCart} disabled={syncing}>{t(syncing ? "loading" : "retry")}</button>
      </div>}
      {error && <Toast kind="error" message={error} />}
      {!cart && !error && <div className="loading">{t("loading")}</div>}
      {cart && !cart.items.length && (
        <>
          <div className="empty-state cart-empty-state">
            {<span className={styles.emptyIcon} aria-hidden="true"><Icon name="ICON-004_Cart" size={48}/></span>}
            <div><p className="eyebrow">Darmalton</p><h2>{t("emptyCart")}</h2><p>{copy.choose}</p>
              <Link className="button" href="/shop">{t("continueShopping")}</Link>
            </div>
          </div>
          <RecentMedicines />
        </>
      )}
      {cart && cart.items.length > 0 && (
        <div className="commerce-layout">
          <div className="cart-list">
            {cart.items.map((item, index) => {
              const name = productName(item.medicine, locale);
              const selected = retailPack(item.medicine, locale);
              const approval = item.authorization;
              const capped = !!approval && (approval.status !== "APPROVED" || approval.remaining_quantity <= 0);
              const media = <MedicineMedia imageUrl={selected.image} form={item.medicine.dosage_form?.name} alt={name} width={92} height={92} sizes="92px" priority={index === 0}/>;
              return (
                <article key={item.id} className="cart-row">
                  {<Link className={styles.photo} href={`/medicines/${item.medicine.id}`}>{media}</Link>}
                  <div className="cart-item-copy">
                    <h2>{<Link href={`/medicines/${item.medicine.id}`}>{name}</Link>}</h2>
                    <p>
                      <bdi>{localizeDigits(selected.strength, locale)}</bdi>
                    </p>
                    {<>
                      <p>{localizeDigits(selected.pack, locale)}</p>
                      {approval ? <div className="cart-authorization">
                        <strong>{approval.status === "APPROVED" ? t("approvedRx") : prescriptionStatus(approval.status,locale)}</strong>
                        <small>{t("allowedQty")} · {formatNumber(approval.max_quantity,locale)} / {t("remainingQty")} · {formatNumber(approval.remaining_quantity,locale)}</small>
                        {approval.expires_at && <small>{t("expires")} · {formatDateTime(approval.expires_at,locale)}</small>}
                        {capped && approval.status === "APPROVED" && <small>{t("limitReached")}</small>}
                      </div> : item.medicine.prescription_required && item.medicine.dispensing_status !== "unverified" && <span className={styles.rx}>{t("requiresRx")}</span>}
                      <p className={styles.unitPrice}>{customerText(locale, "قیمت واحد")} <b>{formatMoney(item.unit_price, locale)}</b></p>
                    </>}
                  </div>
                  <div
                    className="quantity"
                    aria-label={`${t("quantity")}: ${name}`}
                    dir="ltr"
                  >
                    <button
                      onClick={() => update(item.id, item.quantity - 1)}
                      disabled={item.quantity <= 1}
                      aria-label={copy.decrease}
                    >
                      −
                    </button>
                    <span>{formatNumber(item.quantity, locale)}</span>
                    <button
                      onClick={() => update(item.id, item.quantity + 1)}
                      disabled={capped || item.quantity >= item.available_quantity}
                      aria-label={copy.increase}
                    >
                      +
                    </button>
                  </div>
                  <strong className="cart-line-total">{<small>{customerText(locale, "مجموع")}</small>}{formatMoney(item.line_total, locale)}</strong>
                  <button
                    className="danger-link"
                    onClick={() => remove(item.id)}
                  >
                    {t("remove")}
                  </button>
                </article>
              );
            })}
          </div>
          <aside className="summary">
            <h2>{t("summary")}</h2>
            {cart.discount_total && Number(cart.discount_total)>0&&<><div className="summary-row"><span>{t("subtotal")}</span><bdi>{formatMoney((Number(cart.subtotal)+Number(cart.discount_total)).toFixed(2),locale)}</bdi></div><div className="summary-row"><span>{t("savings")}</span><bdi>− {formatMoney(cart.discount_total,locale)}</bdi></div></>}
            <div className="summary-row"><span>{t("deliveryFee")}</span><small>{words(locale,"Calculated at checkout","هنگام ثبت سفارش محاسبه می‌شود","د فرمایش د ثبت پر مهال حسابېږي")}</small></div>
            <div className="summary-row total"><span>{words(locale,"Items total","مجموع اقلام","د توکو ټولټال")}</span><strong>{formatMoney(cart.subtotal, locale)}</strong></div>
            <small>{t("finalPrice")}</small>
            <Link
              className="button wide"
              href={guest ? loginPath("/checkout") : "/checkout"}
            >
              {t("checkout")}
            </Link>
          </aside>
        </div>
      )}
    </section>
  );
}
