"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { ApiError, apiFetch } from "@/lib/api";
import { formatDateTime } from "@/lib/locale";
import { isPrescriptionReviewerRole } from "@/lib/staff-prescriptions";
import {
  assignmentPayload, replyPayload, supportAttachment, supportRoot,
  type Reply, type SupportMessage, type SupportThread, type Topic
} from "@/lib/staff-support";
import type { PageResult, User } from "@/lib/types";
import styles from "./StaffSupportInbox.module.css";

import { topics } from "@/app/account/support/conversations";

function useCopy() {
  const { locale } = useLocale();
  const t = (en: string, fa: string, ps: string) => locale === "en" ? en : locale === "ps-AF" ? ps : fa;
  return {
    locale, t,
    date: (value: string) => formatDateTime(value, locale, { dateStyle: "medium", timeStyle: "short" }),
    topic: (value: Topic) => topics[value] ? t(...topics[value]) : t("Support", "پشتیبانی", "ملاتړ"),
    state: (closed: boolean) => closed ? t("Closed", "بسته", "تړلې") : t("Open", "باز", "پرانیستې"),
    denied: t("This conversation is unavailable to your account.", "این گفت‌وگو برای حساب شما در دسترس نیست.", "ستاسو حساب دې خبرو ته لاسرسی نه لري."),
    error: t("Could not load the latest records. Try again.", "دریافت معلومات تازه ممکن نشد. دوباره کوشش کنید.", "تازه معلومات ترلاسه نه شول. بیا هڅه وکړئ."),
    refresh: t("Refresh", "تازه‌سازی", "تازه کول"),
    loading: t("Loading…", "در حال دریافت…", "معلومات راځي…"),
    cancel: t("Cancel", "انصراف", "لغوه کول"),
  };
}

function denied(error: unknown) {
  return error instanceof ApiError && [401, 403, 404].includes(error.status);
}

function Pages({ data, page, change }: {
  data: PageResult<unknown>; page: number; change: (page: number) => void;
}) {
  const { t } = useCopy();
  if (!data.previous && !data.next) return null;
  return <div className={styles.actions}>
    <button type="button" disabled={!data.previous} onClick={() => change(page - 1)}>
      {t("Previous", "صفحهٔ قبلی", "مخکینۍ پاڼه")}
    </button>
    <button type="button" disabled={!data.next} onClick={() => change(page + 1)}>
      {t("Next", "صفحهٔ بعدی", "بله پاڼه")}
    </button>
  </div>;
}

export function StaffSupportInbox({customer=""}:{customer?:string}) {
  const copy = useCopy();
  const { t, locale } = copy;
  const [page, setPage] = useState(1);
  const [refresh, setRefresh] = useState(0);
  const [selected, select] = useState<string>();
  const [queue, setQueue] = useState("");
  const [result, setResult] = useState<PageResult<SupportThread>>();
  const [status, setStatus] = useState<"loading" | "ready" | "denied" | "error">("loading");

  useEffect(() => {
    if (selected) return;
    let active = true;
    setStatus("loading");
    setResult(undefined);
    void (async () => {
      try {
        const user = await apiFetch<User>("auth/me/");
        if (!active) return;
        if (!isPrescriptionReviewerRole(user.role, user.can_review_prescriptions)) {
          setStatus("denied");
          return;
        }
        const params = new URLSearchParams({page: String(page), queue});
        if(customer)params.set("customer",customer);
        const list = await apiFetch<PageResult<SupportThread>>(`${supportRoot}?${params}`);
        if (active) {
          setResult(list);
          setStatus("ready");
        }
      } catch (error) {
        if (active) setStatus(denied(error) ? "denied" : "error");
      }
    })();
    return () => { active = false; };
  }, [selected, page, refresh, queue, customer]);

  return <section className={`staff-page ${styles.inbox}`} dir={locale === "en" ? "ltr" : "rtl"}>
    <h1>{t("Customer support", "پشتیبانی مشتریان", "د پېرودونکو ملاتړ")}</h1>
    {selected ? <Conversation key={selected} id={selected} back={() => select(undefined)} /> : <>
      <div className={styles.row}>
        <select value={queue} aria-label={t("Queue", "صف", "کتار")}
          onChange={event => { setQueue(event.target.value); setPage(1); }}>
          <option value="">{t("All conversations", "همهٔ گفت‌وگوها", "ټولې خبرې")}</option>
          <option value="mine">{t("Assigned to me", "سپرده‌شده به من", "ما ته سپارل شوې")}</option>
          <option value="open">{copy.state(false)}</option>
          <option value="escalated">{t("Pharmacist review", "بررسی فارمسست", "د درمل جوړونکي کتنه")}</option>
          <option value="closed">{copy.state(true)}</option>
        </select>
        <button onClick={() => setRefresh(n => n + 1)} disabled={status === "loading"}>{copy.refresh}</button>
      </div>
      {status === "loading" && <p role="status">{copy.loading}</p>}
      {status === "denied" && <p role="alert">{copy.denied}</p>}
      {status === "error" && <p role="alert">{copy.error}</p>}
      {result && <>
        {!result.results.length && <p>{t("No conversations.", "گفت‌وگویی نیست.", "خبرې نشته.")}</p>}
        <ul className={styles.list}>
          {result.results.map(item => <li key={item.id}>
            <button className={`${styles.conversation} ${styles.row}`} onClick={() => select(item.id)}>
              <strong>{copy.topic(item.topic)} · <bdi>{item.id.slice(0, 8)}</bdi></strong>
              <span>{item.order_number && <bdi>{item.order_number} · </bdi>}
                {item.assigned_name || t("Unassigned", "تعیین نشده", "نه دي سپارل شوې")}</span>
              <span>{item.escalated && !item.closed ? t("Pharmacist review", "بررسی فارمسست", "د درمل جوړونکي کتنه") : copy.state(item.closed)}</span>
              <time dateTime={item.updated_at}>{copy.date(item.updated_at)}</time>
            </button>
          </li>)}
        </ul>
        <Pages data={result} page={page} change={setPage}/>
      </>}
    </>}
  </section>;
}

function Routing({ thread, disabled, save }: {
  thread: SupportThread; disabled: boolean;
  save: (person: string, escalate: boolean) => void;
}) {
  const { t, date } = useCopy();
  const [escalate, setEscalate] = useState(false);
  const people = (thread.reviewers || []).filter(item => !(escalate || thread.escalated) || item.pharmacist);
  const actions = {
    assigned: t("Assigned", "سپرده شد", "وسپارل شوې"),
    escalated: t("Escalated to a pharmacist", "ارجاع به فارمسست", "درمل جوړونکي ته ولېږل شوې"),
    closed: t("Resolved", "رسیدگی شد", "حل شوه"),
    reopened: t("Reopened", "بازگشایی", "بیا پرانیستل شوه")
  };
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    save(String(new FormData(event.currentTarget).get("reviewer")), escalate);
  }
  return <section className={styles.message}>
    <div className={styles.row}>
      <strong>{t("Assigned to", "مسؤول", "مسؤول")} · <bdi>{thread.assigned_name || "—"}</bdi></strong>
      {thread.order_number && <a href={"/staff/orders?search=" + encodeURIComponent(thread.order_number)}>
        {t("Order", "سفارش", "سپارښتنه")} · <bdi>{thread.order_number}</bdi>
      </a>}
    </div>
    {thread.escalated && !thread.closed && <p>{t("Only a pharmacist can reply or resolve this conversation.",
      "تنها فارمسست می‌تواند پاسخ دهد یا گفت‌وگو را ببندد.", "یوازې درمل جوړونکی ځواب ورکولی او خبرې تړلی شي.")}</p>}
    {thread.closed && thread.resolved_at && <p>{actions.closed} · <bdi>{thread.resolved_name}</bdi> · {date(thread.resolved_at)}</p>}
    {!thread.closed && <form className={styles.actions} onSubmit={submit}>
      {!thread.escalated && <label>
        <input type="checkbox" checked={escalate} onChange={event => setEscalate(event.target.checked)} disabled={disabled}/>
        {" "}{t("Escalate to pharmacist", "ارجاع به فارمسست", "درمل جوړونکي ته لېږل")}
      </label>}
      <select name="reviewer" key={String(escalate)} required disabled={disabled}
        aria-label={t("Assign to", "سپردن به", "سپارل")}>
        <option value="">{t("Choose a reviewer", "مسؤول را انتخاب کنید", "کتونکی وټاکئ")}</option>
        {people.map(item => <option key={item.id} value={item.id}>
          {item.name}{item.self && " · " + t("Me", "خودم", "زه")}
        </option>)}
      </select>
      <button disabled={disabled || !people.length}>{escalate
        ? t("Escalate", "ارجاع", "ولېږئ") : t("Assign", "تعیین", "وسپارئ")}</button>
      {!people.length && <p>{t("No eligible reviewer is active.", "مسؤول واجد شرایط فعال نیست.", "وړ کتونکی فعال نه دی.")}</p>}
    </form>}
    {!!thread.history?.length && <details>
      <summary>{t("Assignment and resolution history", "تاریخچهٔ ارجاع و رسیدگی", "د سپارلو او حل کولو تاریخچه")}</summary>
      <ol className={styles.list}>{thread.history.map((event, index) => <li className={styles.row} key={index}>
        <span>{actions[event.action]} · <bdi>{event.actor || t("Automatic", "خودکار", "اتومات")}</bdi>
          {event.assignee && ["assigned", "escalated"].includes(event.action) && <> · <bdi>{event.assignee}</bdi></>}</span>
        <time dateTime={event.at}>{date(event.at)}</time>
      </li>)}</ol>
    </details>}
  </section>;
}

function Conversation({ id, back }: { id: string; back: () => void }) {
  const copy = useCopy();
  const { t } = copy;
  const path = supportRoot + id + "/";
  const [page, setPage] = useState(1);
  const [refresh, setRefresh] = useState(0);
  const [record, setRecord] = useState<{ thread: SupportThread; messages: PageResult<SupportMessage> }>();
  const [status, setStatus] = useState<"loading" | "ready" | "denied" | "error">("loading");
  const [pending, setPending] = useState<Reply>();
  const [sending, setSending] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [confirm, setConfirm] = useState(false);
  const lock = useRef(false);
  const form = useRef<HTMLFormElement>(null);

  useEffect(() => {
    let active = true;
    setStatus("loading");
    setRecord(undefined);
    Promise.all([
      apiFetch<SupportThread>(path),
      apiFetch<PageResult<SupportMessage>>(path + "messages/?page=" + page)
    ]).then(([thread, messages]) => {
      if (active) {
        setRecord({ thread, messages });
        setStatus("ready");
      }
    }).catch(error => {
      if (active) setStatus(denied(error) ? "denied" : "error");
    });
    return () => { active = false; };
  }, [path, page, refresh]);

  async function assign(person: string, escalate: boolean) {
    if (lock.current || !record) return;
    const payload = assignmentPayload(record.thread, person, escalate);
    if (!payload) return;
    lock.current = true;
    setSending(true);
    setNotice("");
    setError("");
    try {
      await apiFetch(path + "assign/", { method: "POST", body: JSON.stringify(payload) });
      const thread = await apiFetch<SupportThread>(path);
      setRecord(current => current ? {...current, thread} : current);
      setNotice(t("Assignment saved.", "مسؤول تعیین شد.", "مسؤول وټاکل شو."));
    } catch {
      setError(t("Refresh to check the current conversation and reviewer.", "گفت‌وگو را تازه کرده و مسؤول فعلی را بررسی کنید.", "خبرې تازه او اوسنی مسؤول وګورئ."));
    } finally {
      lock.current = false;
      setSending(false);
    }
  }

  async function write(reply?: Reply) {
    if (lock.current || record?.thread.closed || !record) return;
    const data = reply ? replyPayload(reply) : undefined;
    if (reply && !data) {
      setError(t("Enter a message or attach a JPG, PNG or PDF up to 10 MB.",
        "پیام بنویسید یا فایل JPG، PNG یا PDF تا ۱۰ مگابایت ضمیمه کنید.",
        "پیغام ولیکئ یا تر ۱۰ مګابایټو پورې JPG، PNG یا PDF فایل ورسره ولېږئ."));
      return;
    }
    lock.current = true;
    setSending(true);
    setNotice("");
    setError("");
    try {
      await apiFetch(path + (reply ? "messages/" : "close/"), { method: "POST", body: data });
      setPending(undefined);
      setConfirm(false);
      form.current?.reset();
      setNotice(reply ? t("Reply sent.", "پاسخ فرستاده شد.", "ځواب ولېږل شو.") :
        t("Conversation closed.", "گفت‌وگو بسته شد.", "خبرې وتړل شوې."));
      setPage(1);
      setRefresh(n => n + 1);
    } catch (reason) {
      if (denied(reason)) {
        setRecord(undefined);
        setPending(undefined);
        setStatus("denied");
      } else if (reply && (!(reason instanceof ApiError) || reason.status >= 500)) {
        // The server may already have committed. Do not create a second client_id.
        setPending(reply);
        setError(t("No confirmation received. Retry the same reply or refresh to check.",
          "تأیید نرسید. همین پاسخ را دوباره بفرستید یا برای بررسی صفحه را تازه کنید.",
          "تایید را نه رسېد. همدا ځواب بیا ولېږئ یا د کتنې لپاره پاڼه تازه کړئ."));
      } else {
        setPending(undefined);
        setError(t("Could not save. Check the conversation and attachment, then retry.",
          "ذخیره نشد. گفت‌وگو و پیوست را بررسی کنید و دوباره کوشش کنید.",
          "خوندي نه شو. خبرې او فایل وګورئ، بیا هڅه وکړئ."));
      }
    } finally {
      lock.current = false;
      setSending(false);
    }
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return void write(pending);
    const data = new FormData(event.currentTarget);
    const file = data.get("document");
    void write({
      id: crypto.randomUUID(),
      body: String(data.get("body") || ""),
      file: file instanceof File && file.name ? file : undefined
    });
  }

  return <>
    <div className={styles.actions}>
      <button onClick={back} disabled={sending}>{t("Back to inbox", "بازگشت به پیام‌ها", "بېرته پیغامونو ته")}</button>
      <button onClick={() => setRefresh(n => n + 1)} disabled={sending || status === "loading"}>{copy.refresh}</button>
    </div>
    {status === "loading" && <p role="status">{copy.loading}</p>}
    {status === "denied" && <p role="alert">{copy.denied}</p>}
    {status === "error" && <p role="alert">{copy.error}</p>}
    {notice && <p role="status">{notice}</p>}
    {error && <p role="alert">{error}</p>}
    {record && <>
      <div className={styles.row}>
        <h2>{copy.topic(record.thread.topic)} · <bdi>{id.slice(0, 8)}</bdi></h2>
        <strong>{copy.state(record.thread.closed)}</strong>
      </div>
      <Routing key={record.thread.updated_at} thread={record.thread} disabled={sending || !!pending || confirm} save={assign}/>
      <ol className={styles.list}>
        {record.messages.results.map(item => {
          const attachment = supportAttachment(record.thread, item);
          return <li key={item.id} className={styles.message} data-staff={item.from_staff}>
            <div className={styles.row}>
              <strong>{item.from_staff ? t("Staff", "کارمند", "کارکوونکی") : t("Customer", "مشتری", "پېرودونکی")}</strong>
              <time dateTime={item.created_at}>{copy.date(item.created_at)}</time>
            </div>
            {item.body && <p dir="auto">{item.body}</p>}
            {attachment ? <a href={attachment + "?download=1"} download>
              {t("Download attachment", "دانلود پیوست", "فایل کښته کړئ")}
            </a> : item.mime && <small>{t("Attachment restricted to participating staff while open.",
              "پیوست فقط در گفت‌وگوی باز برای کارمند پاسخ‌دهنده در دسترس است.",
              "فایل یوازې د پرانیستو خبرو پر مهال د ځواب ورکوونکي کارکوونکي لپاره شته.")}</small>}
          </li>;
        })}
      </ol>
      {!sending && <Pages data={record.messages} page={page} change={setPage}/>}
      {!record.thread.closed && record.thread.can_respond && <form ref={form} className={styles.compose} onSubmit={submit} method="post" autoComplete="off">
        {pending ? <p dir="auto">{pending.body} <bdi>{pending.file?.name}</bdi></p> : <>
          <label>{t("Reply", "پاسخ", "ځواب")}
            <textarea name="body" dir="auto" rows={3} maxLength={3000} disabled={sending}/>
          </label>
          <label>{t("Optional attachment, up to 10 MB", "پیوست اختیاری، تا ۱۰ مگابایت", "اختیاري فایل، تر ۱۰ مګابایټو پورې")}
            <input type="file" name="document" accept="image/jpeg,image/png,application/pdf" disabled={sending}/>
          </label>
        </>}
        <div className={styles.actions}>
          {!confirm && <button className={styles.primary} disabled={sending} type="submit">
            {pending ? t("Retry same reply", "ارسال دوبارهٔ همین پاسخ", "همدا ځواب بیا ولېږئ") :
              t("Send reply", "فرستادن پاسخ", "ځواب ولېږئ")}
          </button>}
          {pending && <button type="button" disabled={sending} onClick={() => { setPending(undefined); setError(""); }}>
            {t("Discard retry", "لغو ارسال دوباره", "بیا لېږل لغوه کړئ")}
          </button>}
          {!pending && !confirm && <button type="button" disabled={sending} onClick={() => setConfirm(true)}>
            {t("Close conversation", "بستن گفت‌وگو", "خبرې وتړئ")}
          </button>}
          {confirm && <>
            <p>{t("Closing prevents further replies. Continue?", "با بستن، پاسخ دیگر ممکن نیست. ادامه می‌دهید؟", "له تړلو وروسته نور ځواب نه شي لېږل کېدای. دوام ورکوئ؟")}</p>
            <button type="button" className={styles.close} disabled={sending} onClick={() => void write()}>
              {t("Confirm closure", "تأیید بستن", "تړل تایید کړئ")}
            </button>
            <button type="button" disabled={sending} onClick={() => setConfirm(false)}>{copy.cancel}</button>
          </>}
        </div>
      </form>}
    </>}
  </>;
}
