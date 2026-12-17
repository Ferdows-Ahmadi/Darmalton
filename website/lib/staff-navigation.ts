export type StaffRole = "STAFF" | "PHARMACIST" | "ADMIN" | "COURIER";
type Label = readonly [english: string, dari: string, pashto: string];
export type StaffNavigationItem = readonly [
  href: string, label: Label, icon: string, permission?: "admin" | "clinical" | "catalogue"
];

export const staffNavigationGroups: readonly {
  label: Label;
  items: readonly StaffNavigationItem[];
}[] = [
  {
    label: ["Operations", "عملیات", "چارې"],
    items: [
      ["/staff", ["Overview", "نمای کلی", "لنډیز"], "categories"],
      ["/staff/orders", ["Orders", "سفارش‌ها", "فرمایشونه"], "orders"],
      ["/staff/deliveries", ["Deliveries & cash", "تحویل و تسویه", "سپارل او تصفیه"], "truck"],
      ["/staff/customers", ["Customers", "مشتریان", "پېرودونکي"], "account"],
      ["/staff/prescriptions", ["Prescriptions", "نسخه‌ها", "نسخې"], "rx", "clinical"],
      ["/staff/support", ["Support inbox", "پیام‌های پشتیبانی", "د مرستې پیغامونه"], "support", "clinical"],
    ]
  },
  {
    label: ["Pharmacy", "دواخانه", "درملتون"],
    items: [
      ["/staff/catalogue", ["Catalogue & drafts", "فهرست و پیش‌نویس‌ها", "لړلیک او مسودې"], "medicine", "catalogue"],
      ["/staff/medicines", ["Medicines", "دواها", "درمل"], "medicine"],
      ["/staff/products", ["Other products", "سایر محصولات", "نور توکي"], "cart", "clinical"],
      ["/staff/inventory", ["Inventory", "موجودی", "زېرمې"], "inventory"],
      ["/staff/clinical-safety", ["Recalls & pack checks", "فراخوان و بررسی اقلام", "د توکو بېرته غوښتنه او کتنه"], "shield", "clinical"],
      ["/staff/returns", ["Returns", "مرجوعی‌ها", "بېرته سپارل"], "back"],
      ["/staff/purchase-orders", ["Purchases", "خریدها", "پېرودنې"], "cart"],
    ]
  },
  {
    label: ["Business", "مدیریت", "مدیریت"],
    items: [
      ["/staff/finance", ["Finances", "امور مالی", "مالي چارې"], "wallet", "admin"],
      ["/staff/promotions", ["Discounts", "تخفیف‌ها", "تخفیفونه"], "wallet", "admin"],
      ["/staff/payment-methods", ["Payment methods", "روش‌های پرداخت", "د پیسو ورکولو لارې"], "card", "admin"],
      ["/staff/users", ["Staff & accounts", "کارمندان و حساب‌ها", "کارکوونکي او حسابونه"], "account", "admin"],
      ["/staff/reports", ["Inventory report", "گزارش موجودی", "د زېرمې راپور"], "chart"],
      ["/staff/settings", ["Settings", "تنظیمات", "امستنې"], "settings"]
    ]
  },
  {
    label: ["Catalogue setup", "تنظیمات فهرست", "د لړلیک امستنې"],
    items: [
      ["/staff/medicines/import", ["Bulk import", "ورود گروهی", "ډله ییز ثبت"], "share", "admin"],
      ["/staff/categories", ["Categories", "دسته‌بندی‌ها", "ډلې"], "categories"],
      ["/staff/manufacturers", ["Manufacturers", "تولیدکنندگان", "جوړوونکي"], "orders"],
      ["/staff/warehouses", ["Warehouses", "انبارها", "ګودامونه"], "inventory"],
      ["/staff/suppliers", ["Suppliers", "تأمین‌کنندگان", "عرضه کوونکي"], "truck"]
    ]
  },
  {
    label: ["Content", "محتوا", "منځپانګه"],
    items: [
      ["/staff/cms", ["Content centre", "مرکز محتوا", "د منځپانګې مرکز"], "home"],
      ["/staff/cms/banners", ["Banners", "بنرها", "بینرونه"], "photo"],
      ["/staff/cms/announcements", ["Announcements", "اطلاعیه‌ها", "خبرتیاوې"], "bell"],
      ["/staff/cms/pages", ["Pages", "صفحه‌ها", "پاڼې"], "orders"],
      ["/staff/cms/health-articles", ["Health articles", "مقاله‌های سلامت", "روغتیایي مقالې"], "rx"],
      ["/staff/cms/featured-medicines", ["Featured medicines", "دواهای ویژه", "ځانګړي درمل"], "medicine"]
    ]
  }
];

export const staffNavigation = staffNavigationGroups.flatMap(group => group.items);

const daily = new Set(["/staff", "/staff/medicines", "/staff/products", "/staff/inventory", "/staff/prescriptions", "/staff/orders", "/staff/catalogue", "/staff/settings", "/staff/support", "/staff/clinical-safety", "/staff/returns", "/staff/reports", "/staff/deliveries"]);
export function staffNavigationForRole(role: string, clinical = role === "PHARMACIST") {
  if (!["ADMIN", "PHARMACIST", "STAFF", "COURIER"].includes(role)) return [];
  return staffNavigationGroups.map(group => ({
    ...group,
    items: group.items.filter(([href, , , permission]) => {
      if (role === "COURIER") return href === "/staff/deliveries";
      if (role === "PHARMACIST" && !daily.has(href)) return false;
      if (permission === "admin") return role === "ADMIN";
      if (permission === "catalogue") return clinical || role === "ADMIN";
      if (permission === "clinical") return clinical;
      return true;
    })
  })).filter(group => group.items.length > 0);
}
