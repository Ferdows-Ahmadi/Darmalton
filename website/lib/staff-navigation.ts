export type StaffRole = "STAFF" | "PHARMACIST" | "ADMIN" | "COURIER" | "CONTENT";
type Label = readonly [english: string, dari: string, pashto: string];
export type StaffNavigationItem = readonly [href: string, label: Label, icon: string];
export type Access = {
  manager: boolean;
  content: boolean;
  products: boolean;
  pharmacy: boolean;
  finance: boolean;
  payments: boolean;
  dispatch: boolean;
  settle: boolean;
  counter_open: boolean;
};
export const staffNavigationGroups: readonly { label: Label; items: readonly StaffNavigationItem[] }[] = [
  {
    label: ["Pharmacy management", "مدیریت دواخانه", "د درملتون مدیریت"],
    items: [
      ["/staff", ["Overview", "نمای کلی", "لنډیز"], "home"],
      ["/staff/medicines", ["Medicines & Products", "دواها و محصولات", "درمل او توکي"], "medicine"],
      ["/staff/orders", ["Orders", "سفارش‌ها", "فرمایشونه"], "orders"],
      ["/staff/customers", ["Customers", "مشتریان", "پېرودونکي"], "account"],
      [
        "/staff/inventory",
        ["Inventory & Expiry Dates", "موجودی و تاریخ انقضا", "زېرمه او د پای نېټې"],
        "inventory",
      ],
      ["/staff/finance", ["Finance & Reports", "امور مالی و گزارش‌ها", "مالي چارې او راپورونه"], "chart"],
    ],
  },
  {
    label: ["Content management", "مدیریت محتوا", "د منځپانګې مدیریت"],
    items: [
      ["/staff/cms/banners", ["Banners & Images", "بنرها و تصاویر", "بینرونه او انځورونه"], "photo"],
      ["/staff/cms/announcements", ["Announcements", "اطلاعیه‌ها", "خبرتیاوې"], "bell"],
      ["/staff/cms/pages", ["Pages", "صفحات", "پاڼې"], "orders"],
      ["/staff/cms/health-articles", ["Health Articles", "مقالات صحی", "روغتیایي مقالې"], "rx"],
      ["/staff/cms/featured-medicines", ["Featured Medicines", "دواهای ویژه", "ځانګړي درمل"], "medicine"],
    ],
  },
];
export const staffNavigation = staffNavigationGroups.flatMap((g) => g.items);
export function staffNavigationForRole(role: string, access?: Access) {
  if (role === "COURIER" || !["ADMIN", "CONTENT", "PHARMACIST", "STAFF"].includes(role)) return [];
  return staffNavigationGroups
    .map((group, i) => ({
      ...group,
      items: group.items.filter(([path]) => {
        if (i === 1) return access?.content ?? ["ADMIN", "STAFF", "CONTENT", "PHARMACIST"].includes(role);
        if (role === "CONTENT") return false;
        if (path === "/staff/finance") return role === "ADMIN";
        if (path === "/staff/medicines" || path === "/staff/inventory")
          return role === "ADMIN" || (access?.pharmacy ?? role === "PHARMACIST");
        return true;
      }),
    }))
    .filter((group) => group.items.length > 0);
}
const parents: Record<string, string> = {
  sale: "orders",
  sales: "orders",
  deliveries: "orders",
  returns: "orders",
  prescriptions: "orders",
  support: "customers",
  purchase: "inventory",
  "purchase-orders": "inventory",
  "clinical-safety": "inventory",
  reports: "inventory",
  categories: "medicines",
  manufacturers: "medicines",
  suppliers: "inventory",
  warehouses: "inventory",
  promotions: "finance",
};
export function parentPath(path: string) {
  const root = path.split("/")[2];
  if (root === "cms") return path;
  return root ? "/staff/" + (parents[root] || root) : "/staff";
}
