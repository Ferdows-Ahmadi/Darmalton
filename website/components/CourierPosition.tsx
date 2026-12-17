"use client";

import { useEffect, useState } from "react";
import { apiFetch, ApiError } from "@/lib/api";
import { formatDateTime } from "@/lib/locale";
import { useLocale } from "@/components/LocaleProvider";

type Position = {
  active: boolean;
  stale: boolean;
  latitude: string | null;
  longitude: string | null;
  accuracy: number | null;
  recorded_at: string | null;
};

export function CourierPosition({ orderId }: { orderId: string }) {
  const { locale } = useLocale();
  const [fix, setFix] = useState<Position | null>(null);
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    let current: AbortController | undefined;
    let closed = false;
    async function refresh() {
      clearTimeout(timer);
      current?.abort();
      if (closed || document.hidden) { setFix(null); return; }
      const request = new AbortController();
      current = request;
      try {
        const result = await apiFetch<Position>(`tracking/${orderId}/`, {
          signal: request.signal, cache: "no-store",
        });
        if (request.signal.aborted) return;
        setFix(result.active ? result : null);
      } catch (e) {
        if (request.signal.aborted) return;
        setFix(null);
        if (e instanceof ApiError && [401, 403, 404].includes(e.status)) return;
      }
      if (!closed) timer = setTimeout(refresh, 12000);
    }
    document.addEventListener("visibilitychange", refresh);
    void refresh();
    return () => {
      closed = true;
      current?.abort();
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", refresh);
    };
  }, [orderId]);
  if (!fix?.active) return null;
  const [title, waiting, stale, map] = locale === "fa-AF"
    ? ["موقعیت پیک", "در انتظار موقعیت پیک", "آخرین موقعیت گزارش‌شده", "مشاهده در نقشه گوگل"]
    : locale === "en"
      ? ["Courier location", "Waiting for a location update", "Last reported location", "Open in Google Maps"]
      : ["د لېږدوونکي ځای", "د ځای تازه معلوماتو ته انتظار", "وروستی راپور شوی ځای", "په ګوګل نقشه کې وګورئ"];
  const coords = [fix.latitude,fix.longitude].join(",");
  return (
    <section className="care-tracking" aria-label={title}>
      <strong>{fix.stale && fix.recorded_at ? stale : title}</strong>
      {!fix.recorded_at || !fix.latitude || !fix.longitude ? <p>{waiting}</p> : <>
        <p><time dateTime={fix.recorded_at}>{formatDateTime(fix.recorded_at,locale)}</time> · <bdi dir="ltr">±{fix.accuracy} m</bdi></p>
        <p><bdi dir="ltr">{coords}</bdi></p>
        <a href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(coords)}`} target="_blank" rel="noreferrer">{map}</a>
      </>}
    </section>
  );
}
