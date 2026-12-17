type Metric = readonly [string, readonly [string, string, string], string, string, string];
const orders: Metric = ["pending_orders", ["New orders", "سفارش‌های جدید", "نوي فرمایشونه"], "orders", "/staff/orders?status=PENDING", "staff/orders/?status=PENDING"];
const stock: Metric = ["quarantined_stock", ["In quarantine", "در قرنطین", "په قرنطین کې"], "shield", "/staff/inventory?status=QUARANTINED", "operations/inventory-batches/?quality_status=QUARANTINED"];
const prescriptions: Metric = ["new_prescriptions", ["New prescriptions", "نسخه‌های تازه", "نوې نسخې"], "rx", "/staff/prescriptions?status=SUBMITTED", "staff/prescriptions/?status=SUBMITTED"];
const incomplete: Metric = ["incomplete", ["Incomplete medicines", "دواهای ناتکمیل", "نیمګړي درمل"], "medicine", "/staff/medicines?completion=true", "staff/pharmacy/products/?kind=medicine&completion=true"];
const returns: Metric = ["pending_returns", ["New returns", "مرجوعی‌های تازه", "بېرته راغلي توکي"], "back", "/staff/returns?status=REQUESTED", "operations/returns/?status=REQUESTED"];
const purchases: Metric = ["pending_purchases", ["Purchases to review", "خریدهای منتظر تأیید", "د تایید وړ پېرودنې"], "cart", "/staff/purchase-orders?status=SUBMITTED", "operations/purchase-orders/?status=SUBMITTED"];

export function dashboardMetricsForRole(role: string, clinical = role === "PHARMACIST"): Metric[] {
  if (role === "PHARMACIST") return clinical ? [orders, prescriptions, stock, incomplete] : [orders, stock];
  if (role === "ADMIN" || role === "STAFF") return clinical ? [orders, prescriptions, stock, returns] : [orders, returns, purchases, stock];
  return [];
}
