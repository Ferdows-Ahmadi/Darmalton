"use client";

import Link from "next/link";
import { useLocale } from "./LocaleProvider";
import { formatDateTime, formatMoney, productPackCount } from "@/lib/locale";
import { snapshotPack } from "@/lib/storefront";
import { MedicineMedia } from "./MedicineMedia";
import { orderStatus } from "@/lib/status";
import type { Order } from "@/lib/types";

export function OrderCard({ order }: { order: Order }) {
  const { locale } = useLocale();
  const first = order.items[0];
  const pack = first && snapshotPack(first.pack, locale, first);
  return (
    <Link className="order-card" href={`/account/orders/${order.id}`}>
      <div>
        {pack && <MedicineMedia imageUrl={pack.image} form={pack.form} alt={pack.name} width={56} height={56} sizes="56px"/>}
        <span className="eyebrow" dir="ltr">
          {order.order_number}
        </span>
        <h2>{orderStatus(order.status, locale)}</h2>
        <p>
          {formatDateTime(order.placed_at, locale, {
            dateStyle: "medium",
            timeStyle: "short"
          })}
        </p>
      </div>
      <div>
        <strong>{formatMoney(order.grand_total, locale)}</strong>
        <span>{productPackCount(order.items.length, order.items.reduce((sum, item) => sum + item.quantity, 0), locale)}</span>
      </div>
    </Link>
  );
}
