"use client";

// Persian Shop account/orders card, with the immutable order and pack snapshots.
import Link from "next/link";
import { useLocale } from "./LocaleProvider";
import { formatDateTime, formatMoney, formatNumber, localizeDigits, productPackCount } from "@/lib/locale";
import { snapshotPack } from "@/lib/storefront";
import { MedicineMedia } from "./MedicineMedia";
import { orderStatus } from "@/lib/status";
import type { Order } from "@/lib/types";

export function OrderCard({ order }: { order: Order }) {
  const { locale, t } = useLocale();
  return (
    <Link className="ps-order" href={`/account/orders/${order.id}`}>
      <header>
        <div>
          <h2><bdi dir="ltr">{order.order_number}</bdi></h2>
          <time dateTime={order.placed_at}>{formatDateTime(order.placed_at, locale, { dateStyle: "medium", timeStyle: "short" })}</time>
        </div>
        <span className="status">{orderStatus(order.status, locale)}</span>
      </header>
      <ul>
        {order.items.map((item) => {
          const pack = snapshotPack(item.pack, locale, item);
          return (
            <li key={item.id}>
              <MedicineMedia imageUrl={pack.image} form={pack.form} alt="" width={48} height={48} sizes="48px" />
              <div>
                <strong><bdi>{pack.name}</bdi> × {formatNumber(item.quantity, locale)}</strong>
                <small><bdi>{localizeDigits([pack.strength, pack.form, pack.pack].filter(Boolean).join(" · "), locale)}</bdi></small>
              </div>
              <bdi>{formatMoney(item.line_total, locale)}</bdi>
            </li>
          );
        })}
      </ul>
      <div className="ps-order-total">
        <span>{t("total")} <small>({productPackCount(order.items.length, order.items.reduce((sum, item) => sum + item.quantity, 0), locale)})</small></span>
        <strong>{formatMoney(order.grand_total, locale)}</strong>
      </div>
    </Link>
  );
}
