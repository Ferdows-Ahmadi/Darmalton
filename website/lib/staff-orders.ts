export const orderStatuses = ["PENDING","CONFIRMED","PREPARING","READY_FOR_DELIVERY","OUT_FOR_DELIVERY","DELIVERED","CANCELLED","REJECTED"] as const;
export function orderActions(status:string){return ({PENDING:["CONFIRMED","CANCELLED","REJECTED"],CONFIRMED:["PREPARING","CANCELLED"],PREPARING:["READY_FOR_DELIVERY","CANCELLED"],READY_FOR_DELIVERY:["CANCELLED"],OUT_FOR_DELIVERY:["DELIVERED"]} as Record<string,string[]>)[status]||[];}
const labels: Record<string, [string, string, string]> = {
  PURCHASE:["Purchase","خرید","پېر"],
  SALE:["Sale","فروش","پلور"],
  CASH:["Cash","نقد","نغدې"],
  CREDIT:["Credit","نسیه","پور"],
  BANK:["Bank","بانک","بانک"],
  BANK_TRANSFER: ["Bank transfer","انتقال بانکی","بانکي لېږد"],
  HESABPAY: ["HesabPay","HesabPay","HesabPay"],
  HANDOVER_CASH: ["Cash handover submitted","درخواست تحویل پول ثبت شد","د نغدو سپارلو غوښتنه ثبت شوه"],
  REJECT_HANDOVER: ["Cash handover rejected","درخواست تحویل پول رد شد","د نغدو سپارلو غوښتنه رد شوه"],
  SETTLE: ["Cash handover confirmed","تحویل پول تأیید شد","د نغدو سپارل تایید شول"],
  FAILED: ["Payment failed","پرداخت ناموفق","تادیه ناکامه شوه"],
  REFUNDED: ["Refunded","پول بازپرداخت شد","پیسې بېرته ورکړل شوې"],
  EXPENSE: ["Expense","مصرف","لګښت"],
  REFUND: ["Refund","بازپرداخت","بېرته ورکړه"],
  DELIVER: ["Delivered","تحویل‌شده","سپارل شوی"],
  ADJUST: ["Adjustment","تعدیل","سمون"],
  PENDING: ["Pending","منتظر بررسی","په تمه"],
  CONFIRMED: ["Confirmed","تأییدشده","تایید شوی"],
  PREPARING: ["Preparing","در حال آماده‌سازی","چمتو کېږي"],
  READY_FOR_DELIVERY: ["Ready","آماده تحویل","سپارلو ته چمتو"],
  OUT_FOR_DELIVERY: ["In transit","در حال ارسال","په لاره کې"],
  DELIVERED: ["Delivered","تحویل‌شده","سپارل شوی"],
  CANCELLED: ["Cancelled","لغوشده","لغوه شوی"],
  REJECTED: ["Rejected","ردشده","رد شوی"],
  CASH_ON_DELIVERY: ["Cash on delivery","پرداخت هنگام تحویل","د سپارلو پر وخت پیسې"],
  UNPAID: ["Unpaid","پرداخت‌نشده","پیسې نه دي ورکړل شوې"],
  PAID: ["Paid","پرداخت‌شده","پیسې ورکړل شوې"]
};
export function orderStatusLabel(value: string, locale = "fa-AF") {
  return labels[value]?.[locale === "en" ? 0 : locale === "ps-AF" ? 2 : 1] || value.replaceAll("_", " ");
}

export function staffOrderLink(path: "/staff/orders" | "/staff/returns" | "/staff/inventory/ledger", reference: string) {
  return path + "?" + new URLSearchParams({ search: reference });
}

// Translate the service's exact event markers, leaving staff notes and SKU text intact.
const historyMarkers = new Map<string, [string, string, string]>([
  ["PENDING:Order placed", ["Order placed", "سفارش ثبت شد", "فرمایش ثبت شو"]],
  ["OUT_FOR_DELIVERY:courier_pickup", ["Courier picked up the order", "پیک سفارش را دریافت کرد", "لېږدوونکي فرمایش واخیست"]],
  ["DELIVERED:courier_delivered", ["Courier delivered the order", "پیک سفارش را تحویل داد", "لېږدوونکي فرمایش وسپاره"]],
  ["CANCELLED:cancelled_before_pickup", ["Cancelled before pickup", "پیش از دریافت پیک لغو شد", "له اخیستلو مخکې لغوه شو"]],
  ["CANCELLED:returned_to_quarantine", ["Returned to quarantine", "به قرنطین برگشت", "قرنطین ته بېرته وسپارل شو"]]
]);

export function staffHistoryNote(status: string, note: string, locale: string) {
  const known = historyMarkers.get(status + ":" + note);
  return known ? known[locale === "en" ? 0 : locale === "ps-AF" ? 2 : 1] : note;
}
type OrderContext = {
  status:string; assigned_delivery:boolean; prescription_id:string|null;
  payment_method:string; payment_status:string; customer_id:string; branch_id:string;
};
export function availableTransitions(row:OrderContext, clinical:boolean, own:boolean) {
  return orderActions(row.status).filter(target=>{
    if (row.assigned_delivery && (target==="DELIVERED" || target==="CANCELLED")) return false;
    if (target==="CONFIRMED" && row.prescription_id && (!clinical || own)) return false;
    if (row.payment_method==="HESABPAY" && row.payment_status!=="PAID") return ["CANCELLED","REJECTED"].includes(target);
    return true;
  });
}
export function manualReceipt(row:OrderContext, actor:{id:string;role:string}, duties?:{branch_id:string;duty:string}[]) {
  if (actor.role!=="ADMIN" || actor.id===row.customer_id || ["CANCELLED","REJECTED"].includes(row.status)
    || !row.branch_id || !duties?.some(d=>d.duty==="FINANCE" && d.branch_id===row.branch_id)) return null;
  if (row.payment_method==="BANK_TRANSFER" && row.payment_status==="PENDING") return "confirm-transfer";
  if (row.payment_method==="CASH_ON_DELIVERY" && row.payment_status==="UNPAID" && !row.assigned_delivery && row.status==="DELIVERED") return "confirm-cash";
  return null;
}
