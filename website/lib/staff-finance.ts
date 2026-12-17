export const financialLabels = {
  sales: ["Sales", "فروش", "پلور"],
  purchases: ["Purchases", "خرید", "پېر"],
  online: ["Online sales", "فروش آنلاین", "آنلاین پلور"],
  in_store: ["In-store sales", "فروش حضوری", "حضوري پلور"],
  cash_received: ["Cash received", "پول نقد دریافتی", "ترلاسه شوې نغدې"],
  payable: ["Purchases on credit", "خرید نسیه", "په پور پېر"],
  inventory_value: [
    "Physical stock at cost (including holds)",
    "ارزش خرید موجودی با اقلام نگهداری‌شده",
    "د زېرمې پېر ارزښت له ساتل شویو توکو سره",
  ],
  order_value: ["Recorded order value", "ارزش سفارش‌های ثبت شده", "د ثبت شویو فرمایشونو ارزښت"],
  received: ["Money received", "پول دریافت شده", "ترلاسه شوې پیسې"],
  unpaid: ["Unpaid orders", "سفارش‌های پرداخت نشده", "ناورکړل شوي فرمایشونه"],
  courier_cash: ["Cash with couriers now", "پول فعلی نزد پیک‌ها", "اوس له لېږدوونکو سره پیسې"],
  refunds: ["Refunds", "بازپرداخت‌ها", "بېرته ورکړې"],
  delivery_income: ["Delivery income", "درآمد تحویل", "د رسولو عاید"],
  costs: ["Cost of goods sold", "قیمت تمام‌شده اقلام فروخته‌شده", "د پلورل شویو توکو لګښت"],
  expenses: ["Recorded expenses", "مصارف ثبت شده", "ثبت شوي لګښتونه"],
  gross_profit: ["Gross profit", "سود ناخالص", "ناخالصه ګټه"],
  net_profit: ["Net profit", "سود خالص", "خالصه ګټه"],
  electronic_settled: ["Electronic settlements", "تسویه‌های الکترونیکی", "برېښنايي تصفیې"],
} as const;
export type FinancialKey = keyof typeof financialLabels;
export type FinancialSummary = Record<FinancialKey, string | null> & {
  performance: { name: string; units: number; sales: string }[];
  transactions: { order_number: string; method: string; status: string; amount: string | null; at: string }[];
};
export type PaymentMethod = {
  name: string;
  code: string;
  kind: string;
  currencies: string[];
  enabled: boolean;
  available: boolean;
  configured: boolean;
  merchant_reference: string;
};
export function financePath(from: string, to: string) {
  const query = new URLSearchParams();
  if (from) query.set("from", from);
  if (to) query.set("to", to);
  return "staff/finance/" + (query.size ? "?" + query : "");
}
export function moneyKnown(value: unknown): value is string {
  return typeof value === "string" && /^-?\d+(\.\d{1,2})?$/.test(value);
}
export function kabulDate(now = new Date()) {
  return new Intl.DateTimeFormat("sv-SE", {
    timeZone: "Asia/Kabul",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(now);
}
export function financeDates(now = new Date()) {
  const today = kabulDate(now);
  const [year, month, day] = today.split("-").map(Number);
  const date = (offset: number, d: number) =>
    new Date(Date.UTC(year, month - 1 + offset, d)).toISOString().slice(0, 10);
  return [
    { from: today, to: today },
    { from: date(0, day - 1), to: date(0, day - 1) },
    { from: date(0, day - 6), to: today },
    { from: date(0, 1), to: today },
    { from: date(-1, 1), to: date(0, 0) },
  ];
}
export function canEnable(method: PaymentMethod) {
  return editableMethod(method) && method.configured && !!method.merchant_reference.trim();
}
export function editableMethod(method: PaymentMethod) {
  return !["CASH_ON_DELIVERY", "BANK_TRANSFER"].includes(method.code);
}
export function previousKabulDay(now = new Date()) {
  return kabulDate(new Date(now.getTime() - 86400000));
}
type CashRow = {
  expected: string;
  collected: string;
  settled_at: string | null;
  handover_status: string;
  payment_status: string;
  payment_method: string;
  requested_amount: string | null;
  state: string;
};
export function canSubmitHandover(row: CashRow) {
  return (
    row.state === "DELIVERED" &&
    !row.settled_at &&
    row.payment_method === "CASH_ON_DELIVERY" &&
    row.payment_status === "PAID" &&
    row.expected === row.collected &&
    Number(row.expected) > 0 &&
    ["NONE", "REJECTED"].includes(row.handover_status)
  );
}
export function reconciliationActions(row: CashRow, admin: boolean) {
  if (
    row.state !== "DELIVERED" ||
    row.settled_at ||
    row.payment_method !== "CASH_ON_DELIVERY" ||
    !(Number(row.expected) > 0)
  )
    return [];
  if (row.handover_status === "PENDING") {
    if (!admin) return [];
    return row.collected === row.expected &&
      row.requested_amount === row.collected &&
      row.payment_status === "PAID"
      ? ["SETTLE", "REJECT_HANDOVER"]
      : ["REJECT_HANDOVER"];
  }
  if (row.handover_status === "CONFIRMED") return [];
  return ["ADJUST"];
}
