"use client";
import { useRef, useState } from "react";
import { ApiError, apiFetch } from "@/lib/api";
import { useStaffProfile } from "./StaffShell";
import { useStaffText } from "./worklist";

export const root = "staff/counter/";
export type T = ReturnType<typeof useStaffText>;
export type Branch = {
  id: string;
  name: string;
  clinical: boolean;
  finance: boolean;
  preferred: boolean;
  bank: boolean;
};
export type Config = { open: boolean; today: string; branches: Branch[] };
export type Kind = "SALE" | "PURCHASE" | "REFUND";
export type Ticket = {
  id: string;
  reference: string;
  at: string;
  date: string;
  kind: Kind;
  method: string;
  total: string;
  branch: string;
  branch_name: string;
  original: string;
  refunded: boolean;
  invoice: string;
  supplier: string;
};
export type Receipt = Ticket & {
  subtotal: string;
  discount: string;
  received: string;
  change: string;
  notes: string;
  lines: {
    id: string;
    product: string;
    name: string;
    unit: string;
    quantity: number;
    unit_price: string;
    amount: string;
    batch_number: string;
    expiry_date: string | null;
    held: boolean;
    blocked: boolean;
  }[];
  can_refund: boolean;
  can_finish: boolean;
};
export type History = { results: Ticket[]; more: boolean };

export function afn(cents: number) {
  return (cents / 100).toLocaleString("en-US", { maximumFractionDigits: 2 }) + " AFN";
}
export function cents(s: string | null) {
  return Math.round(Number(s || 0) * 100);
}
export function formatted(s: string) {
  return afn(cents(s));
}
export function KindName({ kind }: { kind: Kind }) {
  const t = useStaffText();
  return kind === "SALE"
    ? t("Quick Sale", "فروش حضوری", "حضوري پلور")
    : kind === "PURCHASE"
      ? t("Record Purchase", "ثبت خرید", "پېرود ثبتول")
      : t("Refund", "بازپرداخت", "بېرته تادیه");
}
export function payment(method: string, t: T) {
  return method === "CASH"
    ? t("Cash", "نقد", "نغدي")
    : method === "BANK"
      ? t("Bank transfer", "انتقال بانکی", "بانکي لېږد")
      : t("Payable", "پرداخت‌نشده", "پور");
}
export function problem(e: unknown, t: T) {
  if (!(e instanceof ApiError) || e.status >= 500)
    return t(
      "Connection interrupted. Check receipt history or retry this submission.",
      "ارتباط قطع شد. رسیدها را ببینید یا همین درخواست را دوباره بفرستید.",
      "اړیکه پرې شوه. رسیدونه وګورئ یا همدا غوښتنه بیا ولېږئ.",
    );
  if (e.status === 403)
    return t(
      "Check your branch assignment and sales access.",
      "صلاحیت و دسترسی خود به شعبه را بررسی کنید.",
      "خپل واک او څانګې ته لاسرسی وګورئ.",
    );
  const fields = e.fields;
  if (fields.stock)
    return t(
      "Not enough eligible stock. Refresh the product list.",
      "موجودی قابل فروش کافی نیست. فهرست را تازه کنید.",
      "د پلور وړ توکي بسنه نه کوي. لړ تازه کړئ.",
    );
  if (fields.prescription || fields.customer)
    return t(
      "Check the customer, prescription, pack and quantity.",
      "مشتری، نسخه، بسته و تعداد را بررسی کنید.",
      "پېرودونکی، نسخه، بسته او شمېر وګورئ.",
    );
  if (fields.offer || fields.price)
    return t(
      "The price changed. Remove the item and select it again.",
      "قیمت تغییر کرده است. محصول را حذف و دوباره انتخاب کنید.",
      "بیه بدله شوې ده. توکی لرې او بیا یې وټاکئ.",
    );
  if (fields.product || fields.unit)
    return t(
      "Check the product unit and pharmacist review.",
      "واحد محصول و تأیید فارمسست را بررسی کنید.",
      "د محصول واحد او د درملپوه تایید وګورئ.",
    );
  if (fields.expiry_date || fields.batch_number)
    return t(
      "Check the batch, expiry, supplier and price against existing stock.",
      "شمارهٔ بچ، انقضا، تأمین‌کننده و قیمت را با موجودی قبلی مقایسه کنید.",
      "جوپه، د پای نېټه، عرضه کوونکی او بیه له شته توکو سره وګورئ.",
    );
  if (fields.received) return t("Cash is short.", "پول دریافتی کافی نیست.", "ترلاسه شوې پیسې کمې دي.");
  if (fields.key || fields.original)
    return t(
      "Already submitted. Check the previous receipt.",
      "قبلاً ثبت شده است. رسید قبلی را ببینید.",
      "مخکې ثبت شوی. پخوانی رسید وګورئ.",
    );
  if (fields.reference || fields.payment_reference)
    return t(
      "Check for an existing receipt or transfer with this reference.",
      "رسید یا انتقال قبلی با این مرجع را بررسی کنید.",
      "په دې شمېره پخوانی رسید یا لېږد وګورئ.",
    );
  return t(
    "Check the entries and try again.",
    "معلومات درج‌شده را بررسی کنید و دوباره کوشش کنید.",
    "معلومات وګورئ او بیا هڅه وکړئ.",
  );
}

// Persist only the random request key. No order contents, customer or clinical data in browser storage.
export function usePosting(scope: string) {
  const t = useStaffText();
  const profile = useStaffProfile();
  const box = "darmalton.counter." + profile.id + "." + scope;
  const sending = useRef(false);
  const key = useRef("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [last, setLast] = useState<Receipt>();
  const [recovered, setRecovered] = useState(false);
  async function submit(path: string, body: Record<string, unknown>) {
    if (sending.current) return;
    sending.current = true;
    setError("");
    setBusy(true);
    try {
      let saved = "";
      try {
        saved = sessionStorage.getItem(box) || "";
      } catch {}
      key.current = key.current || saved || crypto.randomUUID();
      if (saved) {
        const found = await apiFetch<History>(root + "history/?key=" + encodeURIComponent(key.current));
        if (found.results.length) {
          const doc = await apiFetch<Receipt>(root + "receipt/" + found.results[0].id + "/");
          setRecovered(true);
          setLast(doc);
          try {
            sessionStorage.removeItem(box);
          } catch {}
          key.current = "";
          return doc;
        }
      }
      try {
        sessionStorage.setItem(box, key.current);
      } catch {}
      const doc = await apiFetch<Receipt>(root + path + "/", {
        method: "POST",
        body: JSON.stringify({ ...body, key: key.current }),
      });
      key.current = "";
      try {
        sessionStorage.removeItem(box);
      } catch {}
      setLast(doc);
      return doc;
    } catch (e) {
      setError(problem(e, t));
    } finally {
      sending.current = false;
      setBusy(false);
    }
  }
  return { submit, busy, error, last, recovered };
}

export function BranchPicker({
  branches,
  id,
  change,
  disabled,
}: {
  branches: Branch[];
  id: string;
  change: (s: string) => void;
  disabled?: boolean;
}) {
  const t = useStaffText();
  if (!branches.length) return null;
  return branches.length === 1 ? (
    <small>{branches[0].name}</small>
  ) : (
    <label>
      {t("Branch", "شعبه", "څانګه")}
      <select disabled={disabled} value={id} onChange={(e) => change(e.target.value)}>
        {branches.map((b) => (
          <option key={b.id} value={b.id}>
            {b.name}
          </option>
        ))}
      </select>
    </label>
  );
}

export function MissingBranch({ failed = false }: { failed?: boolean }) {
  const t = useStaffText();
  return (
    <p role="alert">
      {failed
        ? t(
            "Unable to load. Check the connection and refresh.",
            "بارگذاری نشد. ارتباط را بررسی و صفحه را تازه کنید.",
            "پاڼه پرانیستل نه شوه. اړیکه وګورئ او پاڼه تازه کړئ.",
          )
        : t(
            "Ask the owner for the appropriate branch assignment.",
            "از مالک بخواهید صلاحیت شعبه را برای شما تعیین کند.",
            "له مالک څخه د څانګې د واک غوښتنه وکړئ.",
          )}
    </p>
  );
}
