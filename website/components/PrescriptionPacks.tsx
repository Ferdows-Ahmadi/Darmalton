import { formatDateTime, formatNumber, localizeDigits, textFor, type Locale } from "@/lib/locale";
import { snapshotPack } from "@/lib/storefront";
import type { Prescription } from "@/lib/types";
import Link from "next/link";

export function PrescriptionPacks({ item, locale }: { item: Prescription; locale: Locale }) {
  return <div className="authorized-packs">{item.authorized_medicines.map(row => {
    const pack = snapshotPack(row.pack, locale, row);
    return <div key={row.id}>
      <Link href={`/medicines/${row.medicine_id}`}><strong><bdi>{pack.name}</bdi></strong></Link>
      <small><bdi>{localizeDigits([...new Set([pack.strength, pack.form, pack.pack].filter(Boolean))].join(" · "),locale)}</bdi></small>
      <span>{textFor(locale, "allowedQty")} · {formatNumber(row.max_quantity, locale)}</span>
      {row.remaining_quantity !== undefined && <span>{textFor(locale, "remainingQty")} · {formatNumber(row.remaining_quantity, locale)}</span>}
      {row.instructions && <p dir="auto">{row.instructions}</p>}
    </div>;
  })}{item.expires_at && <p>{textFor(locale,"expires")} · {formatDateTime(item.expires_at,locale)}</p>}</div>;
}
