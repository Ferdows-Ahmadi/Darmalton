"use client";

import { pathFor } from "@/app/account/support/conversations";
import { CareIcon } from "@/components/design/CareIcon";
import Link from "next/link";
import { formatDateTime } from "@/lib/locale";
import { useCallback, useEffect, useState } from "react";
import { useRouter } from "next/navigation";

import { ApiError, apiFetch } from "@/lib/api";
import { accountError } from "@/lib/account-feedback";
import { loginPath } from "@/lib/auth-navigation";
import { AccountShell } from "@/components/AccountShell";
import { useAuthenticated } from "@/components/AuthStateProvider";
import { useLocale } from "@/components/LocaleProvider";
import type { AppNotification, PageResult } from "@/lib/types";

export default function NotificationsPage() {
  const authenticated = useAuthenticated();
  const router = useRouter();
  const [items, setItems] = useState<AppNotification[] | null>(null);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const { locale, t } = useLocale();
  const copy = locale === "en"
    ? { kicker: "Verified account updates", body: "Updates on orders, prescriptions and support conversations.", empty: "New updates will appear here.", unread: "Unread" }
    : locale === "fa-AF"
      ? { kicker: "به‌روزرسانی‌های واقعی حساب", body: "پیام‌های مربوط به سفارش‌ها، نسخه‌ها و پشتیبانی.", empty: "پیام‌های تازه در این‌جا نمایش داده می‌شوند.", unread: "خوانده‌نشده" }
      : { kicker: "د حساب تایید شوي تازه معلومات", body: "د فرمایشونو، نسخو او ملاتړ په اړه پیغامونه.", empty: "تازه پیغامونه به دلته ښکاره شي.", unread: "نه دی لوستل شوی" };

  const load = useCallback(async () => {
    if (!authenticated) {
      router.replace(loginPath("/account/notifications"));
      return;
    }
    setError("");
    try {
      const data = await apiFetch<PageResult<AppNotification>>("notifications/");
      setItems(data.results);
    } catch (caught) {
      if (caught instanceof ApiError && caught.status === 401) {
        router.push(loginPath("/account/notifications"));
        return;
      }
      setError(accountError(caught, locale, t("connection")));
    }
  }, [authenticated, locale, router, t]);

  useEffect(() => { void load(); }, [load]);

  async function markAll() {
    setBusy(true);
    try {
      await apiFetch("notifications/read-all/", { method: "POST", body: "{}" });
      await load();
    } catch (caught) {
      setError(accountError(caught, locale, t("connection")));
    } finally {
      setBusy(false);
    }
  }

  function path(item: AppNotification) {
    if (item.kind === "SUPPORT_REPLY" || item.support_id) return pathFor(item.support_id);
    return item.order_id ? `/account/orders/${item.order_id}` : item.prescription_id ? `/account/prescriptions/${item.prescription_id}` : "/shop";
  }

  async function destination(item: AppNotification) {
    if (!item.read_at) {
      await apiFetch(`notifications/${item.id}/read/`, { method: "POST", body: "{}" });
    }
    return path(item);
  }

  return <section className="page-section notification-page"><AccountShell>
    <header className="notification-heading">
      <div><p className="eyebrow">{copy.kicker}</p><h1>{t("notifications")}</h1><p className="muted">{copy.body}</p></div>
      <button className="secondary" disabled={busy || !items?.some((item) => !item.read_at)} onClick={markAll}>{t("markAllRead")}</button>
    </header>
    {error && <div className="error-box" role="alert"><p>{error}</p><button onClick={() => void load()}>{t("retry")}</button></div>}
    {!items && !error && <div className="loading">{t("loading")}</div>}
    {items?.length === 0 && <div className="empty-state"><h2>{t("noNotifications")}</h2><p>{copy.empty}</p></div>}
    <div className="notification-list">{items?.map((item) => <Link
      href={path(item)} prefetch={false}
      onClick={async (event) => { event.preventDefault(); try { router.push(await destination(item)); } catch (caught) { setError(accountError(caught, locale, t("connection"))); } }}
      className={`notification-card ${item.read_at ? "is-read" : "is-unread"}`}
      key={item.id}
    ><span aria-hidden="true"><CareIcon name={item.order_id ? "truck" : item.prescription_id ? "rx" : item.support_id ? "support" : "bell"} /></span><div><strong>{locale === "en" ? item.title_en || copy.kicker : locale === "ps-AF" ? item.title_ps || (item.kind === "SUPPORT_REPLY" ? "د ملاتړ نوی ځواب" : copy.kicker) : item.title}</strong><p>{locale === "en" ? item.message_en || copy.body : locale === "ps-AF" ? item.message_ps || (item.kind === "SUPPORT_REPLY" ? "د ځواب لوستلو لپاره خپلې خبرې اترې پرانیزئ." : copy.body) : item.message}</p><small>{formatDateTime(item.created_at, locale)}</small></div>{!item.read_at && <i aria-label={copy.unread}/>}</Link>)}</div>
  </AccountShell></section>;
}
