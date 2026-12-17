"use client";

import Link from "next/link";
import { CareIcon } from "@/components/design/CareIcon";
import { useCallback, useEffect, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";

import { isOrderingOpen } from "@/lib/storefront-policy";
import { CourierPosition } from "@/components/CourierPosition";
import { ApiError, apiFetch } from "@/lib/api";
import { accountError } from "@/lib/account-feedback";
import { loginPath } from "@/lib/auth-navigation";
import { AccountShell } from "@/components/AccountShell";
import { useAuthenticated, useCustomerSession } from "@/components/AuthStateProvider";
import { useLocale } from "@/components/LocaleProvider";
import { formatDateTime, formatMoney, formatNumber, localizeDigits, productPackCount } from "@/lib/locale";
import { snapshotPack } from "@/lib/storefront";
import { MedicineMedia } from "@/components/MedicineMedia";
import { OrderReturn } from "@/components/OrderReturn";
import { orderStatus } from "@/lib/status";
import type { Order } from "@/lib/types";

export default function OrderPage() {
  const authenticated = useAuthenticated();
  const {demo} = useCustomerSession();
  const [changing,setChanging] = useState(false);
  const [changeError,setChangeError] = useState("");
  const { id } = useParams<{ id: string }>();
  const query = useSearchParams();
  const router = useRouter();
  const [order, setOrder] = useState<Order | null>(null);
  const [error, setError] = useState("");
  const { locale, t } = useLocale();
  const [paying,setPaying]=useState(false);
  const tr = (fa: string, ps: string, en: string) => locale === "fa-AF" ? fa : locale === "en" ? en : ps;
  async function openGateway(orderId:string) {
    if (paying) return;
    setPaying(true);
    try {
      const {url}=await apiFetch<{url:string}>(`payments/${orderId}/checkout/`,{method:"POST",body:"{}"});
      if (new URL(url).protocol !== "https:") throw new Error();
      window.location.assign(url);
    } catch {
      setChangeError(tr("وضعیت پرداخت را بررسی کنید","د پیسو حالت وګورئ","Check your payment status."));
      setPaying(false);
    }
  }
  const copy = locale === "en"
    ? { unavailable: "Order unavailable", placed: "Order placed successfully. The pharmacy team will now review it.", refresh: "Refresh status", placedOn: "Placed", items: "Order items", cod: "Cash on delivery", address: "Delivery address", placedNote: "Order placed" }
    : locale === "fa-AF"
      ? { unavailable: "سفارش در دسترس نیست", placed: "سفارش با موفقیت ثبت شد. داروخانه اکنون آن را بررسی می‌کند.", refresh: "تازه‌سازی وضعیت", placedOn: "ثبت در", items: "محصولات سفارش", cod: "پرداخت هنگام تحویل", address: "آدرس تحویل", placedNote: "سفارش ثبت شد" }
      : { unavailable: "فرمایش نشته", placed: "فرمایش په بریالیتوب ثبت شو. د درملتون ډله به یې اوس وګوري.", refresh: "حالت تازه کول", placedOn: "ثبت شوی", items: "د فرمایش توکي", cod: "د سپارلو پر مهال نغدې پیسې", address: "د سپارلو پته", placedNote: "فرمایش ثبت شو" };

  const load = useCallback(async function load() {
    if (!authenticated) {
      router.replace(loginPath(`/account/orders/${id}`));
      return;
    }
    try {
      setOrder(await apiFetch<Order>(`orders/${id}/`));
      setError("");
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        router.push(loginPath(`/account/orders/${id}`));
      }
      else setError(accountError(err, locale, t("connection")));
    }
  }, [authenticated, id, locale, router, t]);

  useEffect(() => {
    void load();
  }, [load]);

  async function changeOrder(advance: boolean) {
    if (changing || (!advance && !window.confirm(t("confirmCancellation")))) return;
    setChanging(true);setChangeError("");
    try {
      await apiFetch(advance ? `demo/orders/${id}/advance/` : `orders/${id}/cancel/`, {method:"POST",body:"{}"});
      await load();
    } catch (error) {setChangeError(accountError(error,locale,t("connection")));}
    finally {setChanging(false);}
  }

  if (error) {
    const content = (
        <div className="empty-state error-state">
          <h1>{copy.unavailable}</h1>
          <p>{error}</p>
        </div>
    );
    return <section className="page-section narrow">{<AccountShell>{content}</AccountShell>}</section>;
  }
  if (!order) {
    return (
      <section className="page-section narrow">
        {<AccountShell><div className="loading">{t("loading")}</div></AccountShell>}
      </section>
    );
  }

  return (
    <section className="page-section narrow">
      <AccountShell>
      {query.get("placed") && order.status === "PENDING" && (
        <div className="success-banner">
          {copy.placed}
        </div>
      )}
      <div className="order-title">
        <div>
          <p className="eyebrow" dir="ltr">
            {order.order_number}
          </p>
          <h1>{orderStatus(order.status, locale)}</h1>
          <p>
            {copy.placedOn}{" "}
            {formatDateTime(order.placed_at, locale, {
              dateStyle: "medium",
              timeStyle: "short"
            })}
          </p>
        </div>
        <button className="secondary" onClick={load}>
          {copy.refresh}
        </button>
      </div>
      <div className="actions">{order.status === "PENDING" && <button className="secondary" disabled={changing} onClick={()=>changeOrder(false)}>{t("cancelOrder")}</button>}
        {demo && !["CANCELLED","DELIVERED"].includes(order.status) && <button className="secondary" disabled={changing} onClick={()=>changeOrder(true)}>{t("simulateDelivery")}</button>}
      </div>{changeError && <p role="alert">{changeError}</p>}
      <section className="care-tracking"><header><i><CareIcon name="truck" size={30}/></i><div><strong>{orderStatus(order.status,locale)}</strong><small dir="ltr">{order.order_number}</small></div></header>
        {!["CANCELLED","REJECTED"].includes(order.status) && <ol className="care-progress">{["PENDING","CONFIRMED","PREPARING","READY_FOR_DELIVERY","OUT_FOR_DELIVERY","DELIVERED"].map(stage=><li key={stage} aria-current={stage===order.status?"step":undefined} data-reached={stage===order.status||order.status_history.some(h=>h.to_status===stage)}><span/><small>{orderStatus(stage,locale)}</small></li>)}</ol>}
        <Link href="/contact">{t("contact")}</Link></section>
      {order.status === "OUT_FOR_DELIVERY" && <CourierPosition key={order.id} orderId={order.id} />}
      <section className="care-tracking">
        <strong>{t("payment")} · {({
          PAID:tr("پرداخت شد","ورکړل شو","Paid"),
          PENDING:tr("در انتظار تأیید","د تایید په تمه","Pending confirmation"),
          UNPAID:tr("پرداخت نشده","ناورکړل شوې","Unpaid"),
          FAILED:tr("پرداخت ناموفق","تادیه ناکامه شوه","Payment failed"),
          REFUNDED:tr("بازپرداخت شد","بېرته ورکړل شو","Refunded")
        } as Record<string,string>)[order.payment_status] ?? "—"}</strong>
        {order.payment_method === "BANK_TRANSFER" && order.payment_status === "PENDING" && order.status === "PENDING" && <p>{order.transfer_instructions}</p>}
        {isOrderingOpen() && order.payment_method === "HESABPAY" && order.payment_status === "PENDING" && order.status === "PENDING" &&
          <button className="secondary" disabled={paying} onClick={() => openGateway(order.id)}>{tr("پرداخت با حساب‌پی","د حساب پی له لارې تادیه","Pay with HesabPay")}</button>}
      </section>
      <div className="status-timeline">
        {order.status_history.map((item) => (
          <div key={item.id}>
            <span />
            <p>
              <strong>{orderStatus(item.to_status, locale)}</strong>
              <small>
                {formatDateTime(item.created_at, locale)}{" "}
                {item.note &&
                  `· ${item.note === "Order placed" ? copy.placedNote : item.note}`}
              </small>
            </p>
          </div>
        ))}
      </div>
      <div className="panel">
        <h2>{copy.items}</h2>
        <p>{productPackCount(order.items.length, order.items.reduce((sum, item) => sum + item.quantity, 0), locale)}</p>
        {order.items.map(item => {
          const pack = snapshotPack(item.pack, locale, item);
          return <div className="order-pack-line" key={item.id}>
            <MedicineMedia imageUrl={pack.image} form={pack.form} alt={pack.name} width={64} height={64} sizes="64px"/>
            <div><strong><bdi>{pack.name}</bdi></strong><small><bdi>{localizeDigits([...new Set([pack.strength,pack.form,pack.pack].filter(Boolean))].join(" · "),locale)}</bdi></small>
              <small>{formatNumber(item.quantity,locale)} × {formatMoney(item.unit_price, locale)}</small></div>
            <div><small>{t("lineTotal")}</small><strong>{formatMoney(item.line_total, locale)}</strong></div>
          </div>;
        })}
        <div className="summary-row"><span>{t("subtotal")}</span><strong>{formatMoney((Number(order.subtotal) + Number(order.discount_total)).toFixed(2), locale)}</strong></div>
        <div className="summary-row"><span>{t("savings")}</span><strong>{formatMoney(order.discount_total, locale)}</strong></div>
        <div className="summary-row"><span>{t("deliveryFee")}</span><strong>{formatMoney(order.delivery_fee, locale)}</strong></div>
        <div className="summary-row total">
          <span>{t("total")} · {order.payment_method === "BANK_TRANSFER" ? tr("انتقال بانکی","بانکي لېږد","Bank transfer") : order.payment_method === "HESABPAY" ? "HesabPay" : copy.cod}</span>
          <strong>{formatMoney(order.grand_total, locale)}</strong>
        </div>
      </div>
      <div className="panel">
        <h2>{copy.address}</h2>
        <p>
          {order.delivery_address.recipient_name} ·{" "}
          <bdi dir="ltr">{order.delivery_address.recipient_phone}</bdi>
        </p>
        <p>
          {order.delivery_address.street_address}،{" "}
          {order.delivery_address.city}، {order.delivery_address.province}
        </p>
      </div>
      {!demo && order.status === "DELIVERED" && <OrderReturn key={order.id} order={order} />}
      </AccountShell>
    </section>
  );
}
