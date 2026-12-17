"use client";

import { FormEvent, useEffect, useRef, useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { apiFetch } from "@/lib/api";
import { formatMoney, formatNumber } from "@/lib/locale";
import type { Order, PageResult } from "@/lib/types";

type Request = {
  id: string;
  return_number: string;
  status: string;
  approved_refund_amount: string;
  items: { order_item_id: string; quantity_requested: number; medicine_name: string }[];
};

export function OrderReturn({ order }: { order: Order }) {
  const { locale, t } = useLocale();
  const tr = (en: string, fa: string, ps: string) =>
    locale === "en" ? en : locale === "fa-AF" ? fa : ps;
  const [history, setHistory] = useState<Request[] | null>(null);
  const [revision, refresh] = useState(0);
  const [error, setError] = useState(false);
  const [choose, setChoose] = useState(false);
  const [busy, setBusy] = useState(false);
  const posting = useRef(false);

  useEffect(() => {
    const controller = new AbortController();
    async function load() {
      const rows: Request[] = [];
      let page = 1;
      while (!controller.signal.aborted) {
        const result = await apiFetch<PageResult<Request>>(`returns/?order=${order.id}&page=${page}`, {
          signal: controller.signal,
        });
        rows.push(...result.results);
        if (!result.next) break;
        page += 1;
      }
      if (!controller.signal.aborted) setHistory(rows);
    }
    load().catch(() => {
      if (!controller.signal.aborted) setError(true);
    });
    return () => controller.abort();
  }, [order.id, revision]);

  const states: Record<string, string> = {
    REQUESTED: tr("Awaiting review", "در انتظار بررسی", "کتنې ته په تمه"),
    APPROVED: tr("Approved", "تأیید شد", "تایید شوه"),
    REJECTED: tr("Declined", "رد شد", "رد شوه"),
    PICKUP_SCHEDULED: tr("Pickup scheduled", "زمان دریافت تعیین شد", "د اخیستلو وخت وټاکل شو"),
    PICKED_UP: tr("Picked up", "جمع‌آوری شد", "راټول شو"),
    RECEIVED: tr("Received at pharmacy", "به دواخانه رسید", "درملتون ته ورسېد"),
    VERIFIED: tr("Checked", "بررسی شد", "وکتل شو"),
    REFUND_PENDING: tr("Refund pending", "در انتظار بازپرداخت", "د پیسو بېرته ورکولو ته په تمه"),
    REFUNDED: tr("Refunded", "بازپرداخت شد", "پیسې بېرته ورکړل شوې"),
    CANCELLED: tr("Cancelled", "لغو شد", "لغوه شوه"),
  };
  const remaining = new Map(order.items.map((item) => [item.id, item.quantity]));
  for (const row of history || []) {
    if (["REJECTED", "CANCELLED"].includes(row.status)) continue;
    for (const item of row.items) {
      remaining.set(
        item.order_item_id,
        (remaining.get(item.order_item_id) || 0) - item.quantity_requested,
      );
    }
  }
  const eligible = order.items.filter((item) => (remaining.get(item.id) || 0) > 0);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (posting.current || !history || error) return;
    const data = new FormData(event.currentTarget);
    const items = eligible
      .map((item) => ({ order_item_id: item.id, quantity: Number(data.get(item.id)) }))
      .filter((item) => item.quantity > 0);
    const reason = String(data.get("reason") || "").trim();
    if (!reason || !items.length) {
      setChoose(true);
      return;
    }
    posting.current = true;
    setBusy(true);
    setChoose(false);
    try {
      const row = await apiFetch<Request>("returns/", {
        method: "POST",
        body: JSON.stringify({ order_id: order.id, reason, items }),
      });
      setHistory([row, ...history]);
    } catch {
      // A timed out POST may have succeeded. Check the owner's requests before offering another.
      setError(true);
    } finally {
      setBusy(false);
      posting.current = false;
    }
  }

  return (
    <section className="panel" aria-labelledby="returns-title">
      <h2 id="returns-title">{tr("Returns", "مرجوعی", "بېرته سپارل")}</h2>
      <div aria-live="polite">
        {history?.map((row) => (
          <div key={row.id}>
            <strong>
              <bdi>{row.return_number}</bdi> · {states[row.status] || t("loading")}
            </strong>
            {row.items.map((item) => (
              <p key={item.order_item_id}>
                <bdi>{item.medicine_name}</bdi> × {formatNumber(item.quantity_requested, locale)}
              </p>
            ))}
            {["REFUND_PENDING", "REFUNDED"].includes(row.status) && (
              <p>{formatMoney(row.approved_refund_amount, locale)}</p>
            )}
          </div>
        ))}
      </div>
      {error ? (
        <div role="alert">
          <p>
            {tr(
              "Check your return history before trying again.",
              "پیش از کوشش دوباره، سابقه مرجوعی را بررسی کنید.",
              "بیا هڅه کولو مخکې خپلې پخوانۍ غوښتنې وګورئ.",
            )}
          </p>
          <button
            className="secondary"
            onClick={() => {
              setHistory(null);
              setError(false);
              refresh((value) => value + 1);
            }}
          >
            {t("retry")}
          </button>
        </div>
      ) : !history ? (
        <p>{t("loading")}</p>
      ) : (
        eligible.length > 0 && (
          <details key={history.length}>
            <summary>{tr("Request a return", "درخواست مرجوعی", "د بېرته سپارلو غوښتنه")}</summary>
            <form className="form" onSubmit={submit}>
              <p>
                {tr(
                  "Enter the quantities to return. Wait for the pharmacy to confirm before sending anything back.",
                  "تعداد مرجوعی را وارد کنید. پیش از بازگرداندن کالا منتظر تأیید دواخانه باشید.",
                  "شمېر ولیکئ. د توکو بېرته لېږلو مخکې د درملتون تایید ته انتظار وکړئ.",
                )}
              </p>
              {eligible.map((item) => (
                <label key={item.id}>
                  <bdi>
                    {item.medicine_name} {item.strength} {item.dosage_form}
                  </bdi>{" "}
                  · {tr("Up to", "تا", "تر")} {formatNumber(remaining.get(item.id)!, locale)}
                  <input
                    name={item.id}
                    type="number"
                    min={0}
                    max={remaining.get(item.id)}
                    step={1}
                    placeholder="0"
                  />
                </label>
              ))}
              <label>
                {tr("Reason", "دلیل مرجوعی", "لامل")}
                <input name="reason" required maxLength={240} dir="auto" />
              </label>
              {choose && (
                <p role="alert">
                  {tr(
                    "Enter a quantity and reason.",
                    "تعداد و دلیل را وارد کنید.",
                    "شمېر او لامل ولیکئ.",
                  )}
                </p>
              )}
              <button className="primary" disabled={busy}>
                {busy ? t("loading") : tr("Send request", "ارسال درخواست", "غوښتنه واستوئ")}
              </button>
            </form>
          </details>
        )
      )}
    </section>
  );
}
