"use client";

import { useSearchParams } from "next/navigation";
import { FormEvent, Suspense, useState } from "react";
import Link from "next/link";
import { useLocale } from "@/components/LocaleProvider";
import { CourierPosition } from "@/components/CourierPosition";
import { useStaffProfile } from "@/components/staff/StaffShell";
import { canSubmitHandover, reconciliationActions } from "@/lib/staff-finance";
import { orderStatusLabel, staffOrderLink } from "@/lib/staff-orders";
import { formatDateTime } from "@/lib/locale";
import { Pages, useStaffText, useWorklist, useWorklistActions } from "@/components/staff/worklist";
import type { PageResult } from "@/lib/types";
import "../worklist.css";

type Duty = { branch_id: string; branch_name: string; duty: "DISPATCH" | "FINANCE" | "COURIER"; available: boolean };
type Order = { order_id: string; order_number: string; branch_id: string };
type Courier = { user_id: string; name: string; branch_id: string; available: boolean };
type Delivery = Order & {
  id: string; courier_id: string; state: string; expected: string; collected: string;
  outstanding: string; remitted: string | null; settled_at: string | null;
  settlement_difference: string; destination: Record<string, string>;
  handover_status: "NONE"|"PENDING"|"CONFIRMED"|"REJECTED"; requested_amount:string|null;
  payment_method:string; payment_status:string; delivery_fee:string; accepted_at:string|null; started_at:string|null;
};
type Balance = { branch_id: string; courier_id: string; collected: string; expected: string };
type CashDay = Balance & { date: string; refunds: string; remitted: string; settlement_difference: string };
type Entry = { action: string; amount: string | null; reference: string; reason: string; created_at: string };
const base = "operations/deliveries/";

export default function Deliveries() {
  return <Suspense><DeliveryList/></Suspense>;
}

function DeliveryList() {
  const orderId = useSearchParams().get("order");
  const t = useStaffText();
  const { locale } = useLocale();
  const { revision, busy, message, refresh, submit } = useWorklistActions();
  const [page, setPage] = useState(1);
  const [day, setDay] = useState("");
  const [audit, setAudit] = useState("");
  const [tracking, setTracking] = useState("");
  const [activeOnly,setActiveOnly]=useState(false);
  const [edit, setEdit] = useState<{ id: string; action: string }>();
  const duties = useWorklist<Duty[]>(base + "context/", revision);
  const has = (duty: Duty["duty"], branch?: string) =>
    duties.data?.some(row => row.duty === duty && (!branch || row.branch_id === branch));
  const deliveries = useWorklist<PageResult<Delivery>>(duties.data?.length ? base + "?page=" + page + (orderId?"&order="+encodeURIComponent(orderId):"") + (activeOnly?"&active=true":"") : "", revision);
  const names = useWorklist<{cash_names: Record<string,string>}>(has("FINANCE") ? "staff/overview/" : "", revision);
  const nameFor=(id:string)=>names.data?.cash_names[id]||t("Courier","پیک","لېږدوونکی");
  const ready = useWorklist<Order[]>(has("DISPATCH") ? base + "ready/" : "", revision);
  const couriers = useWorklist<Courier[]>(has("DISPATCH") ? base + "couriers/" : "", revision);
  const balances = useWorklist<Balance[]>(has("FINANCE") ? base + "balances/" : "", revision);
  const me = useStaffProfile();
  const daily = useWorklist<CashDay[]>(has("FINANCE") ? base + "daily/" + (day ? "?date=" + encodeURIComponent(day) : "") : "", revision);
  const entries = useWorklist<Entry[]>(audit ? base + audit + "/history/" : "", revision);
  const labels: Record<string, string> = {
    CANCELLED: t("Cancelled", "لغو شد", "لغوه شوه"),
    DISPOSED: t("Disposed", "امحا شد", "له منځه یوړل شول"),
    CANCEL_DISPATCH: t("Cancel before pickup", "لغو پیش از دریافت", "له اخیستلو مخکې لغوه کول"),
    DISPOSE: t("Record disposal", "ثبت امحا", "د له منځه وړلو ثبت"),
    DECLINED: t("Declined · reassign", "رد شد · واگذاری دوباره", "رد شو · بیا وسپارئ"),
    DECLINE: t("Decline assignment", "رد مأموریت", "د دندې ردول"),
    ASSIGNED: t("Assigned", "سپرده شده", "سپارل شوی"),
    IN_TRANSIT: t("In transit", "در راه", "په لاره کې"),
    DELIVERED: t("Delivered", "تحویل شد", "وسپارل شو"),
    FAILED: t("Delivery failed", "تحویل ناموفق", "سپارل ناکام شول"),
    REFUSED: t("Refused", "رد شده", "رد شوی"),
    QUARANTINED: t("Quarantined", "قرنطین شده", "قرنطین شوی"),
    PICKUP: t("Confirm pickup", "تأیید دریافت بسته", "د بستې اخیستل تایید کړئ"),
    DELIVER: t("Record delivery", "ثبت تحویل", "سپارل ثبت کړئ"),
    REFUSE: t("Customer refused", "مشتری نپذیرفت", "پېرودونکي ونه منله"),
    FAIL: t("Report failed delivery", "ثبت تحویل ناموفق", "ناکامه سپارنه ثبت کړئ"),
    RECEIVE_RETURN: t("Receive in quarantine", "دریافت در قرنطین", "قرنطین ته یې وسپارئ"),
    SETTLE: t("Settle cash", "تسویهٔ نقدی", "نغدې پیسې تصفیه کړئ"),
    ADJUST: t("Correct collection", "اصلاح مبلغ دریافتی", "ترلاسه شوې پیسې سمې کړئ"),
    ASSIGN: t("Assign courier", "تعیین پیک", "لېږدوونکی وټاکئ"),
    ACCEPT:t("Accept assignment","قبول مأموریت","دنده ومنئ"),
    START:t("Start delivery","آغاز تحویل","سپارل پیل کړئ"),
    HANDOVER_CASH:t("Request cash handover","درخواست تحویل پول","د نغدو سپارلو غوښتنه"),
    REJECT_HANDOVER:t("Reject handover","رد تحویل پول","د نغدو سپارل رد کړئ"),
    REJECTED:t("Handover rejected","تحویل پول رد شد","د نغدو سپارل رد شول"),
    PENDING:t("Awaiting handover confirmation","منتظر تأیید تحویل پول","د نغدو تایید ته په تمه"),
    CONFIRMED:t("Cash confirmed","تحویل پول تأیید شد","نغدې تایید شوې"),
  };
  const proof = t("Receipt or evidence reference", "شمارهٔ رسید یا سند", "د رسید یا سند شمېره");
  const total = t("Expected", "مبلغ مورد انتظار", "تمه شوې پیسې");
  const collected = t("Collected", "دریافت شده", "ترلاسه شوې پیسې");
  const money = (value: string) => new Intl.NumberFormat(locale, { style: "currency", currency: "AFN" }).format(Number(value));

  function assignment(order: Order) {
    const options = couriers.data?.filter(c => c.branch_id === order.branch_id && c.available);
    return <form key={order.order_id} onSubmit={async event => {
      event.preventDefault();
      const ref=event.currentTarget.elements.namedItem("reference") as HTMLInputElement;
      if (!ref.value.trim()) ref.value="ASSIGN-"+crypto.randomUUID();
      const values = new FormData(event.currentTarget);
      await submit(base, { order_id: order.order_id, courier_id: values.get("courier"), reference: values.get("reference") });
    }}>
      <label><bdi>{order.order_number}</bdi>
        <select name="courier" required defaultValue="">
          <option value="">{t("Choose an available courier", "پیک آماده را انتخاب کنید", "شته لېږدوونکی وټاکئ")}</option>
          {options?.map(c => <option key={c.user_id} value={c.user_id}>{c.name || t("Courier","پیک","لېږدوونکی")}</option>)}
        </select>
      </label>
      {options?.length === 0 && <p role="status">{t(
        "No courier is available at this branch. Ask the courier to start a shift, then refresh.",
        "در این شعبه پیک آماده نیست. پس از آغاز نوبت پیک، فهرست را تازه کنید.",
        "په دې څانګه کې لېږدوونکی نشته. د لېږدوونکي د نوبت له پیل وروسته لړلیک تازه کړئ."
      )}</p>}
      <label>{t("Assignment reference (optional)","شماره تعیین پیک (اختیاری)","د ټاکنې شمېره (اختیاري)")}
        <input name="reference" maxLength={120} placeholder={t("Generated automatically","خودکار ساخته می‌شود","په خپله جوړېږي")}/></label>
      <button type="submit" disabled={busy || !options?.length}>{labels.ASSIGN}</button>
    </form>;
  }

  async function record(event: FormEvent<HTMLFormElement>, row: Delivery, action: string) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const body: Record<string, unknown> = { reference: form.get("reference"), reason: form.get("reason") || "" };
    if (form.has("amount")) body.amount = form.get("amount");
    if (action === "HANDOVER_CASH") body.amount = row.collected;
    if (action !== "SETTLE") body.action = action;
    const path = base + row.id + (action === "SETTLE" ? "/settle/" : "/event/");
    if (await submit(path, body)) setEdit(undefined);
  }

  return <section className="staff-worklist" dir={locale === "en" ? "ltr" : "rtl"}>
    <header><h1>{t("Delivery and cash settlement", "تحویل و تسویهٔ نقدی", "سپارل او د نغدو پیسو تصفیه")}</h1>
      <button type="button" onClick={refresh}>{t("Refresh", "تازه‌سازی", "تازه کول")}</button>
    </header>
    {message && <p role="status">{message}</p>}
    {[duties, deliveries, ready, couriers, balances, daily, entries].some(r => r.failed) &&
      <p role="alert">{t("Could not load the worklist. Refresh to try again.", "فهرست باز نشد. دوباره تازه کنید.", "لړلیک خلاص نه شو. بیا یې تازه کړئ.")}</p>}
    {duties.data?.length === 0 && <p>{t("No assigned delivery duties.", "مسئولیت تحویل به شما سپرده نشده است.", "تاسو ته د سپارلو دنده نه ده ټاکل شوې.")}</p>}
    {duties.data?.filter(d => d.duty === "COURIER").map(d => <header key={d.branch_id}>
      <strong>{d.branch_name}</strong>
      <button type="button" disabled={busy} aria-pressed={d.available} onClick={() => submit(base + "availability/", { branch_id: d.branch_id, available: !d.available })}>
        {d.available ? t("Available · end shift", "آماده · پایان نوبت", "چمتو یم · دنده پای ته رسول") : t("Start shift", "آغاز نوبت", "دنده پیل کړئ")}
      </button>
    </header>)}
    {!!ready.data?.length && <section><h2>{t("Ready for pickup", "آمادهٔ دریافت", "اخیستلو ته چمتو")}</h2>{ready.data.filter(o=>!orderId||o.order_id===orderId).map(assignment)}</section>}
    {!!balances.data?.length && <section><h2>{t("Unsettled cash by courier", "مبالغ تصفیه‌نشده نزد پیک", "له لېږدوونکي سره پاتې پیسې")}</h2>
      {balances.data.map(b => <div key={b.branch_id + b.courier_id}><bdi>{nameFor(b.courier_id)}</bdi> · {collected} {money(b.collected)} · {total} {money(b.expected)}</div>)}
    </section>}
    {has("FINANCE") && <section>
      <header><h2>{t("Daily cash statement", "صورت حساب نقدی روزانه", "د نغدو پیسو ورځنی حساب")}</h2>
        <label>{t("Kabul date · blank for today", "تاریخ کابل · خالی برای امروز", "د کابل نېټه · د نن لپاره تش")}
          <input type="date" value={day} onChange={event => setDay(event.target.value)} />
        </label></header>
      {daily.data?.length === 0 && <p>{t("No cash closed on this date.", "در این تاریخ تسویه‌ای ثبت نشده است.", "په دې نېټه تصفیه نشته.")}</p>}
      {daily.data?.map(row => <article key={row.branch_id + row.courier_id}>
        <strong>{duties.data?.find(d => d.branch_id === row.branch_id)?.branch_name} · <bdi>{row.date} · {nameFor(row.courier_id)}</bdi></strong>
        <p>{total} {money(row.expected)} · {collected} {money(row.collected)} · {t("Remitted", "تحویل خزانه", "سپارل شوې پیسې")} {money(row.remitted)}</p>
        <p>{t("Difference", "تفاوت", "توپیر")} {money(row.settlement_difference)} · {t("Refunds", "بازپرداخت", "بېرته ورکړې")} {money(row.refunds)}</p>
      </article>)}
    </section>}
    {duties.data?.length ? <button aria-pressed={activeOnly} onClick={()=>{setTracking("");setPage(1);setActiveOnly(!activeOnly);}}>
      {activeOnly?t("Show all deliveries","نمایش همه تحویل‌ها","ټولې سپارنې وښایئ"):t("Open deliveries and cash only","فقط تحویل و پول در جریان","یوازې روانې سپارنې او پاتې پیسې")}
    </button> : null}
    {deliveries.data?.count === 0 && <p>{t("No deliveries yet.", "تحویلی ثبت نشده است.", "لا کومه سپارنه نشته.")}</p>}
    {deliveries.data?.results.map(row => {
      const courier = has("COURIER", row.branch_id) && me.id===row.courier_id;
      const dispatcher = has("DISPATCH", row.branch_id);
      const finance = has("FINANCE", row.branch_id);
      const actions: string[] = [];
      if (courier && row.state === "ASSIGNED" && !row.accepted_at) actions.push("DECLINE");
      if (courier && row.state === "ASSIGNED") actions.push(row.accepted_at?"PICKUP":"ACCEPT");
      if (courier && row.state === "IN_TRANSIT") {
        if (!row.started_at) actions.push("START");
        actions.push("DELIVER", "FAIL", "REFUSE");
      }
      if (courier && canSubmitHandover(row)) actions.push("HANDOVER_CASH");
      if (dispatcher && ["ASSIGNED", "DECLINED"].includes(row.state) && Number(row.expected) > 0) actions.push("CANCEL_DISPATCH");
      if (dispatcher && row.state === "QUARANTINED" && me.can_review_prescriptions) actions.push("DISPOSE");
      if (dispatcher && ["FAILED", "REFUSED"].includes(row.state)) actions.push("RECEIVE_RETURN");
      if (finance && row.courier_id!==me.id) actions.push(...reconciliationActions(row,me.role==="ADMIN"));
      const active = edit?.id === row.id && actions.includes(edit.action) ? edit.action : "";
      const dest = row.destination;
      return <article key={row.id}>
        <header><h2><bdi>{row.order_number}</bdi></h2><strong>{labels[row.state]}</strong></header>
        {(dispatcher || finance) && me.role !== "COURIER" &&
          <Link href={staffOrderLink("/staff/orders",row.order_number)} className="ops-link">
            {t("Review order","بررسی سفارش","فرمایش وګورئ")}
          </Link>}
        <div>{orderStatusLabel(row.payment_method,locale)} · {orderStatusLabel(row.payment_status,locale)}</div>
        {row.handover_status!=="NONE" && <strong>{labels[row.handover_status]} {row.requested_amount && money(row.requested_amount)}</strong>}
        {dispatcher && row.state==="IN_TRANSIT" && row.started_at && <>
          <button type="button" aria-expanded={tracking===row.id} onClick={()=>setTracking(tracking===row.id?"":row.id)}>
            {t("Courier location","موقعیت پیک","د لېږدوونکي ځای")}</button>
          {tracking===row.id && <CourierPosition key={row.order_id} orderId={row.order_id}/>}
        </>}
        <div>{total} <strong>{money(row.expected)}</strong> · {collected} {money(row.collected)}</div>
        <small>{t("Delivery fee","هزینه تحویل","د سپارلو لګښت")} · {money(row.delivery_fee)} · {t("Outstanding","باقی‌مانده","پاتې")} · {money(row.outstanding)}</small>
        {row.settled_at && <div>{t("Settled", "تصفیه شد", "تصفیه شوې")} {money(row.remitted || "0")} · {t("Difference", "تفاوت", "توپیر")} {money(row.settlement_difference)}</div>}
        {dest.recipient_name && <div>{dest.recipient_name} · <bdi>{dest.recipient_phone}</bdi><br />
          {[dest.province, dest.city, dest.district, dest.street_address, dest.landmark, dest.delivery_instructions].filter(Boolean).join(" · ")}</div>}
        {dispatcher && ["ASSIGNED", "DECLINED"].includes(row.state) && assignment(row)}
        {finance && canSubmitHandover(row) &&
          <p>{t("Waiting for the assigned courier to submit a cash handover.", "منتظر درخواست تحویل پول از پیک تعیین‌شده باشید.", "د ټاکل شوي پیک د نغدو پیسو سپارلو غوښتنې ته انتظار وکړئ.")}</p>}
        {finance && row.state === "DELIVERED" && row.collected !== row.expected &&
          <p role="alert">{t("Reconcile the collection before settling.", "پیش از تسویه مبلغ دریافتی را مطابقت دهید.", "تر تصفیې مخکې ترلاسه شوې پیسې پرتله کړئ.")}</p>}
        {(finance || dispatcher) && <>
          <button type="button" aria-expanded={audit === row.id} onClick={() => setAudit(audit === row.id ? "" : row.id)}>
            {t("Receipt history", "تاریخچهٔ رسیدها", "د رسیدونو مخینه")}</button>
          {audit === row.id && <ol>{entries.data?.map(entry => <li key={entry.reference}>
            {labels[entry.action]} · <bdi>{entry.reference}</bdi> · {formatDateTime(entry.created_at, locale, { timeZone: "Asia/Kabul" })}
            {entry.amount !== null && <> · {money(entry.amount)}</>} {entry.reason}
          </li>)}</ol>}
        </>}
        <div className="work-actions">{actions.map(action => <button type="button" key={action} onClick={() => setEdit({ id: row.id, action })}>{labels[action]}</button>)}</div>
        {active && <form key={active} onSubmit={event => record(event, row, active)}>
          <label>{proof}<input name="reference" required maxLength={120} /></label>
          {["DELIVER", "SETTLE", "ADJUST"].includes(active) && <label>
            {active === "ADJUST" ? t("Signed adjustment (AFN)", "تعدیل مثبت یا منفی (افغانی)", "مثبت یا منفي بدلون (افغانۍ)") : t("Amount received (AFN)", "مبلغ دریافتی (افغانی)", "ترلاسه شوې پیسې (افغانۍ)")}
            <input name="amount" type="number" step="0.01" required min={active === "ADJUST" ? undefined : 0}
              defaultValue={active==="DELIVER"?row.expected:undefined}
              readOnly={active==="DELIVER" && Number(row.expected)===0}/>
          </label>}
          {active !== "PICKUP" && <label>{t("Reason for exception or difference", "دلیل رویداد یا تفاوت", "د ستونزې یا توپیر لامل")}
            <input name="reason" maxLength={240} required={["DECLINE", "FAIL", "REFUSE", "RECEIVE_RETURN", "ADJUST", "CANCEL_DISPATCH", "DISPOSE","REJECT_HANDOVER"].includes(active)} />
          </label>}
          <button type="submit" disabled={busy}>{labels[active]}</button>
          <button type="button" onClick={() => setEdit(undefined)}>{t("Cancel", "انصراف", "لغوه کول")}</button>
        </form>}
      </article>;
    })}
    <Pages page={page} result={deliveries.data} change={setPage} />
  </section>;
}
