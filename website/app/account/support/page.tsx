"use client";

import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { AccountShell } from "@/components/AccountShell";
import { useCustomerSession } from "@/components/AuthStateProvider";
import { CareIcon } from "@/components/design/CareIcon";
import { useLocale } from "@/components/LocaleProvider";
import { ApiError, apiFetch } from "@/lib/api";
import { loginPath } from "@/lib/auth-navigation";
import { words } from "@/lib/design-copy";
import { formatDateTime } from "@/lib/locale";
import { isOrderingOpen } from "@/lib/storefront-policy";
import {
  AccessChanged, Unavailable, attachment, loadHistory, messagePayload,
  pathFor, sendMessage, topics, type Attempt, type History, type Topic
} from "./conversations";
import styles from "./support.module.css";

function useCopy() {
  const { locale, t } = useLocale();
  const tr = (en: string, fa: string, ps: string) => words(locale, en, fa, ps);
  return {
    t, tr,
    date: (value: string) => formatDateTime(value, locale, { dateStyle: "medium", timeStyle: "short" }),
    topic: (name: Topic) => Object.hasOwn(topics, name) ? tr(...topics[name]) : t("support"),
    state: (closed: boolean) => closed ? tr("Closed", "بسته", "تړلې") : tr("Open", "باز", "پرانیستې"),
    unavailable: tr("This conversation is unavailable.", "این گفت‌وگو در دسترس نیست.", "دا خبرې اترې د لاسرسي وړ نه دي."),
    paused: tr("New messages are currently unavailable.", "ارسال پیام جدید فعلاً ممکن نیست.", "اوس د نوي پیغام لېږل ممکن نه دي.")
  };
}

export default function SupportPage() {
  const { authenticated, owner } = useCustomerSession();
  const thread = useSearchParams().get("conversation");
  const { t, unavailable } = useCopy();
  return (
    <section className="page-section">
      <AccountShell>
        <header className="section-heading">
          <h1>{t("support")}</h1>
          <Link className="button secondary" href="/help">{t("help")}</Link>
        </header>
        {authenticated && owner
          ? <Inbox key={JSON.stringify([owner, thread])} owner={owner} thread={thread} />
          : <p role="status">{unavailable}</p>}
      </AccountShell>
    </section>
  );
}

function Inbox({ owner, thread }: { owner: string; thread: string | null }) {
  const copy = useCopy();
  const { t, tr } = copy;
  const router = useRouter();
  const [data, setData] = useState<History | null>(null);
  const [error, setError] = useState<"denied" | "failed" | null>(null);
  const [page, setPage] = useState(1);
  const [version, setVersion] = useState(0);
  const [compose, setCompose] = useState(false);
  const [locked, setLocked] = useState(false);

  function refresh(nextPage = page) {
    setData(null);
    setError(null);
    setCompose(false);
    setLocked(false);
    setPage(nextPage);
    setVersion(v => v + 1);
  }

  useEffect(() => {
    const controller = new AbortController();
    const { signal } = controller;
    loadHistory(apiFetch, owner, thread, page, isOrderingOpen(), signal)
      .then(result => { if (!signal.aborted) setData(result); })
      .catch(caught => {
        if (signal.aborted) return;
        if (caught instanceof ApiError && caught.status === 401) {
          router.replace(loginPath(pathFor(thread)));
          return;
        }
        const denied = caught instanceof AccessChanged ||
          (caught instanceof ApiError && [403, 404].includes(caught.status));
        setError(denied ? "denied" : "failed");
      });
    return () => controller.abort();
  }, [owner, page, router, thread, version]);

  const canWrite = isOrderingOpen() && data?.accepting === true;
  return (
    <div className={styles.inbox}>
      <div className={styles.controls}>
        {thread !== null && <Link className="button secondary" href="/account/support">
          {tr("All conversations", "همهٔ گفت‌وگوها", "ټولې خبرې اترې")}
        </Link>}
        {canWrite && !thread && !compose && <button onClick={() => setCompose(true)}>
          {tr("New conversation", "گفت‌وگوی جدید", "نوې خبرې اترې")}
        </button>}
        <button className="secondary" disabled={locked || (!error && !data)} onClick={() => refresh()}>
          {tr("Refresh", "تازه‌سازی", "تازه کول")}
        </button>
      </div>
      {error && <p role="alert" className="form-error">{error === "denied" ? copy.unavailable : t("connection")}</p>}
      {!data && !error && <p role="status">{t("loading")}</p>}
      {data?.kind === "threads" && <>
        {compose && canWrite && <Composer owner={owner} thread={null} options={data.options} lock={setLocked}
          cancel={() => setCompose(false)} refresh={() => refresh()} success={id => router.replace(pathFor(id))} />}
        {!data.items.results.length && !compose && <div className="empty-state">
          <CareIcon name="support" size={40} />
          <h2>{tr("No conversations yet", "تا هنوز گفت‌وگویی ندارید", "لا مو خبرې نه دي کړې")}</h2>
          {!canWrite && <p>{copy.paused}</p>}
          <Link href="/contact" className="button secondary">{t("contact")}</Link>
        </div>}
        {data.items.results.length > 0 && !canWrite && <p className="muted">{copy.paused}</p>}
        <ul className={styles.threads}>
          {data.items.results.map(item => <li key={item.id}>
            <Link href={pathFor(item.id)} prefetch={false}>
              <div>
                <strong>{copy.topic(item.topic)}</strong>
                <time dateTime={item.updated_at}>{copy.date(item.updated_at)}</time>
              </div>
              <span className="status">{copy.state(item.closed)}</span>
            </Link>
          </li>)}
        </ul>
      </>}
      {data?.kind === "messages" && <>
        <div className={styles.heading}>
          <h2>{copy.topic(data.thread.topic)}</h2>
          <span className="status">{copy.state(data.thread.closed)}</span>
        </div>
        <ol className={styles.messages}>
          {[...data.items.results].reverse().map(item => {
            const href = attachment(data.thread.id, item);
            return <li key={item.id} data-staff={item.from_staff}>
              <header>
                <strong>{item.from_staff ? tr("Pharmacy", "داروخانه", "درملتون") : tr("You", "شما", "تاسو")}</strong>
                <time dateTime={item.created_at}>{copy.date(item.created_at)}</time>
              </header>
              {item.body && <p dir="auto">{item.body}</p>}
              {href && <a href={href} referrerPolicy="no-referrer" target="_blank" rel="noopener noreferrer">
                <CareIcon name="photo" size={18} />{t("file")}
              </a>}
            </li>;
          })}
        </ol>
        {canWrite && page === 1 && <Composer owner={owner} thread={data.thread.id}
          lock={setLocked} refresh={() => refresh(1)} success={() => refresh(1)} />}
        {!canWrite && !data.thread.closed && <p className="muted">{copy.paused}</p>}
      </>}
      {data && (data.items.next || data.items.previous) && <div className={styles.controls}>
        <button className="secondary" disabled={locked || page === 1 || !data.items.previous} onClick={() => refresh(page - 1)}>
          {data.kind === "messages" ? tr("Newer messages", "پیام‌های تازه‌تر", "نوي پیغامونه") : t("previous")}
        </button>
        <button className="secondary" disabled={locked || !data.items.next} onClick={() => refresh(page + 1)}>
          {data.kind === "messages" ? tr("Older messages", "پیام‌های قدیمی‌تر", "پخواني پیغامونه") : t("next")}
        </button>
      </div>}
    </div>
  );
}

function Composer({ owner, thread, options = [], success, lock, cancel, refresh }: {
  options?: Topic[];
  owner: string; thread: string | null; success: (id: string) => void;
  lock: (locked: boolean) => void; cancel?: () => void; refresh: () => void;
}) {
  const { t, tr, paused } = useCopy();
  const router = useRouter();
  const active = useRef<AbortController | null>(null);
  const [pending, setPending] = useState<Attempt | null>(null);
  const [notice, setNotice] = useState("");
  const [sending, setSending] = useState(false);
  useEffect(() => () => active.current?.abort(), []);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (active.current || !isOrderingOpen()) return;
    const fields = new FormData(event.currentTarget);
    const file = fields.get("document");
    const attempt: Attempt = pending ?? {
      id: crypto.randomUUID(),
      thread,
      topic: thread ? undefined : fields.get("topic") as Topic,
      body: String(fields.get("body") ?? ""),
      file: file instanceof File && file.name ? file : undefined
    };
    if (!messagePayload(attempt)) {
      setNotice(tr("Enter a message or choose a valid file.", "پیام بنویسید یا فایل معتبر انتخاب کنید.", "پیغام ولیکئ یا سم فایل وټاکئ."));
      return;
    }

    const controller = new AbortController();
    active.current = controller;
    setSending(true);
    lock(true);
    setNotice("");
    try {
      const id = await sendMessage(apiFetch, owner, attempt, isOrderingOpen(), controller.signal);
      if (!controller.signal.aborted) success(id);
    } catch (caught) {
      if (controller.signal.aborted) return;
      if (caught instanceof ApiError && caught.status === 401) {
        router.replace(loginPath(pathFor(thread)));
        return;
      }
      if (caught instanceof AccessChanged ||
        (caught instanceof ApiError && ([403, 404].includes(caught.status) || caught.fields.conversation))) {
        refresh();
        return;
      }
      active.current = null;
      setSending(false);
      if (!pending && (caught instanceof Unavailable || (caught instanceof ApiError && [400, 413, 415].includes(caught.status)))) {
        lock(false);
        setPending(null);
        setNotice(caught instanceof Unavailable ? paused : tr("Check the message and file.", "پیام و فایل را بررسی کنید.", "پیغام او فایل وګورئ."));
      } else {
        // Ambiguous result. Retry only this exact payload and UUID, on explicit action.
        setPending(attempt);
        setNotice(tr("Delivery is unconfirmed. Retry this message or check your history.",
          "ارسال پیام تأیید نشد. دوباره کوشش کنید یا تاریخچه را ببینید.",
          "د پیغام لېږل تایید نه شول. بیا هڅه وکړئ یا پخواني پیغامونه وګورئ."));
      }
    }
  }

  return (
    <form className={`panel ${styles.compose}`} onSubmit={submit} autoComplete="off" method="post">
      <fieldset disabled={sending || !!pending}>
        {!thread && <label>{tr("Topic", "موضوع", "موضوع")}
          <select name="topic" required>
            {options.map(key => <option key={key} value={key}>{tr(...topics[key])}</option>)}
          </select>
        </label>}
        <label>{t("response")}<textarea name="body" maxLength={3000} rows={4} /></label>
        <label>{t("chooseFile")} ({t("optional")})
          <input name="document" type="file" accept=".png,.jpg,.jpeg,.pdf,image/jpeg,image/png,application/pdf" />
          <small>{t("uploadHint")}</small>
        </label>
      </fieldset>
      {notice && <p role="alert" className="form-error">{notice}</p>}
      <div className={styles.controls}>
        <button type="submit" disabled={sending}>{t(sending ? "loading" : pending ? "retry" : "send")}</button>
        {pending ? <button type="button" className="secondary" disabled={sending} onClick={refresh}>{t("cancel")}</button>
          : cancel && <button type="button" className="secondary" disabled={sending} onClick={cancel}>{t("cancel")}</button>}
      </div>
    </form>
  );
}
