"use client";

import Image from "next/image";
import { useEffect, useRef, type ReactNode } from "react";
import { ApiError, backendProxyPath } from "@/lib/api";
import { StaffIcon } from "./StaffIcon";
import { useStaffText } from "./worklist";
import css from "./Unified.module.css";

export const endpoint = "staff/products/";
export type T = ReturnType<typeof useStaffText>;
export type Choices = {
  branches: { id: string; name: string }[];
  branch: string | null;
  category: string[];
  manufacturer: string[];
  dosage_form: string[];
  days: number;
  low: number;
  require_photo: boolean;
  admin: boolean;
};
export type Lot = {
  id: string;
  batch: string;
  expiry: string | null;
  status: string;
  quantity: number | null;
  reserved: number;
  physical: number | null;
  historical: boolean;
  expired: boolean;
  recalled: boolean;
  purchase_price: string;
  selling_price: string;
};
export type Product = {
  id: string;
  name: string;
  type: string;
  kind: string;
  sku: string;
  category: string;
  generic: string;
  manufacturer: string;
  strength: string;
  pack_size: string;
  barcode: string;
  selling_unit: string;
  selling_price: string | null;
  purchase_price: string | null;
  expiry: string | null;
  available: number | null;
  physical: number | null;
  held: number;
  classification: string;
  linked: boolean;
  active: boolean;
  flags: string[];
  photos: string[];
  missing: string[];
  signature: string;
  batches: Lot[];
  brand_name_dari: string;
  brand_name_pashto: string;
};
export type Detail = Product & {
  fields: Record<string, string>;
  proposed: boolean;
  stale: boolean;
  listed_name: string | null;
  history: {
    created_at: string;
    batch__batch_number: string;
    transaction_type: string;
    direction: string;
    quantity: number;
    resulting_quantity: number;
    notes: string;
  }[];
  changes: { created_at: string; action: string; notes: string }[];
  source: null | {
    flags: string[];
    question: string;
    row: number;
    origin: Record<string, string | number>;
    name: string;
    photo?: string;
    comparisons: string[];
    sale: string | null;
    batch_sale: string | null;
    needs_resolution: boolean;
  };
};
export type Mode = "add" | "edit" | "view" | "history" | "stock" | "excel" | "choose";
export type Open = (mode: Mode, id?: string, batch?: string) => void;

export function labels(t: T): Record<string, string> {
  return {
    available: t("In stock", "موجود", "شته"),
    out: t("Out of stock", "ناموجود", "نشته"),
    low: t("Low stock", "موجودی کم", "کمه زېرمه"),
    expiring: t("Expiring soon", "نزدیک انقضا", "ختمېدو ته نږدې"),
    expired: t("Expired", "منقضی", "وخت تېر"),
    pending: t("Awaiting verification", "در انتظار تأیید", "تایید ته منتظر"),
    review: t("Supplier review", "بررسی اطلاعات تأمین‌کننده", "د عرضه کوونکي د معلوماتو کتنه"),
    quarantine: t("Quarantined or blocked", "قرنطین یا مسدود", "قرنطین یا تړلی"),
    incomplete: t("Incomplete information", "معلومات ناقص", "نیمګړي معلومات"),
    inactive: t("Inactive", "غیرفعال", "نافعال"),
    new: t("Add medicine / product", "افزودن دوا یا محصول", "درمل یا توکی زیاتول"),
    purchase: t("Record purchase", "ثبت خرید", "پېر ثبتول"),
    sale: t("Quick sale", "فروش حضوری", "مخامخ پلور"),
    edit: t("Edit", "ویرایش", "سمون"),
    stock: t("Adjust stock", "اصلاح موجودی", "زېرمه سمول"),
    history: t("Stock history", "تاریخچه موجودی", "د زېرمې مخینه"),
    view: t("View", "مشاهده", "کتل"),
    excel: t("Import Excel", "وارد کردن اکسل", "اکسل راوړل"),
    archive: t("Archive", "بایگانی", "آرشیف"),
    restore: t("Restore", "بازگردانی", "بېرته راوستل"),
    name: t("Medicine / product name", "نام دوا یا محصول", "د درملو یا توکي نوم"),
    category: t("Category", "دسته‌بندی", "ډله"),
    manufacturer: t("Brand / manufacturer", "برند / تولیدکننده", "نښه یا جوړوونکی"),
    strength: t("Dosage / strength", "دوز / قوت", "دوز یا قوت"),
    description: t("Description", "توضیحات", "تشریح"),
    quantity: t("Stock quantity", "تعداد / موجودی", "شمېر / زېرمه"),
    purchase_cost: t("Purchase price", "قیمت خرید", "د پېر بیه"),
    selling_price: t("Selling price", "قیمت فروش", "د پلور بیه"),
    expiry: t("Expiry date", "تاریخ انقضا", "د پای نېټه"),
    photos: t("Product photograph", "تصویر محصول", "د توکي انځور"),
    classification: t("Prescription requirement", "نیاز به نسخه", "د نسخې اړتیا"),
    pack_size: t("Pack size", "اندازه بسته", "د بستې اندازه"),
    selling_unit: t("Selling unit", "واحد فروش", "د پلور واحد"),
    dosage_form: t("Dosage form", "شکل دوایی", "د درملو بڼه"),
    batch: t("Batch number", "شماره بچ", "د بستې شمېره"),
    barcode: t("Barcode", "بارکد", "بارکوډ"),
    generic_name: t("Generic name", "نام علمی", "علمي نوم"),
    storage_instructions: t("Storage conditions", "شرایط نگهداری", "د ساتنې شرایط"),
    country_of_manufacture: t("Country of manufacture", "کشور سازنده", "جوړوونکی هېواد"),
    branch: t("Branch", "شعبه", "څانګه"),
    physical: t("Physical", "موجودی فزیکی", "فزیکي شمېر"),
    count: t("Available", "قابل فروش", "د پلور وړ"),
    actions: t("Actions", "اقدام‌ها", "چارې"),
    save: t("Save", "ذخیره", "ساتل"),
    cancel: t("Cancel", "انصراف", "لغوه"),
    loading: t("Loading…", "در حال دریافت…", "رااخیستل کېږي…"),
    resolution: t(
      "Confirm the supplier’s product identity",
      "تأیید هویت محصول تأمین‌کننده",
      "د عرضه کوونکي توکی تایید کړئ",
    ),
    items: t("Products", "محصولات", "توکي"),
    retry: t("Try again", "کوشش دوباره", "بیا هڅه"),
    saved: t("Changes saved", "تغییرات ذخیره شد", "بدلونونه خوندي شول"),
    notes: t("Reason", "دلیل", "لامل"),
  };
}

export function failure(e: unknown, t: T) {
  const fallback = t(
    "Could not save. Check the form and try again.",
    "ذخیره نشد. معلومات را بررسی و دوباره کوشش کنید.",
    "معلومات وګورئ او بیا هڅه وکړئ.",
  );
  if (!(e instanceof ApiError)) return fallback;
  const f = e.fields;
  if (e.status === 403)
    return t(
      "An assigned pharmacist must complete this action.",
      "این کار را فارمسست موظف انجام دهد.",
      "دا کار ټاکل شوی فارمسست ترسره کوي.",
    );
  if ("signature" in f || "base" in f || "revision" in f || "expected_reserved_quantity" in f)
    return t(
      "This item changed. Reopen it to check the current details.",
      "معلومات تغییر کرده است. محصول را دوباره باز کنید.",
      "معلومات بدل شوي دي. توکی بیا پرانیزئ.",
    );
  if ("duplicate" in f || "barcode" in f)
    return t(
      "Check for an existing product or duplicate barcode.",
      "محصول مشابه یا بارکد تکراری را بررسی کنید.",
      "ورته توکی یا تکراري بارکوډ وګورئ.",
    );
  if ("file" in f)
    return t(
      "Use the exported workbook. Keep existing codes and omit formulas.",
      "فایل صادرشده را بدون فرمول و با کدهای اصلی استفاده کنید.",
      "صادر شوی فایل له اصلي کوډونو او بې فورمولونو وکاروئ.",
    );
  if ("quantity" in f || "unit" in f || "unit_cost" in f)
    return t(
      "Check quantity, exact pack, unit and purchase price. To save an incomplete product, leave quantity blank.",
      "تعداد، بسته، واحد و قیمت خرید را بررسی کنید. برای ذخیره محصول ناقص، تعداد را خالی بگذارید.",
      "شمېر، بسته، واحد او د پېر بیه وګورئ. د نیمګړي توکي لپاره شمېر تش پرېږدئ.",
    );
  const names = labels(t);
  const bad = Object.keys(f)
    .map(
      (k) =>
        names[
          (
            {
              brand_name: "name",
              photo: "photos",
              batch_number: "batch",
              expiry_date: "expiry",
            } as Record<string, string>
          )[k] || k
        ],
    )
    .filter(Boolean);
  return bad.length
    ? t("Check these entries", "این موارد را بررسی کنید", "دا معلومات وګورئ") + " · " + bad.join("، ")
    : fallback;
}

export function Overlay({
  title,
  close,
  children,
  busy = false,
}: {
  title: string;
  close: () => void;
  children: ReactNode;
  busy?: boolean;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const t = useStaffText();
  useEffect(() => {
    const el = ref.current;
    el?.showModal();
    return () => el?.close();
  }, []);
  return (
    <dialog
      ref={ref}
      aria-labelledby="product-title"
      className={css.dialog}
      onCancel={(e) => {
        e.preventDefault();
        if (!busy) close();
      }}
    >
      <header className={css.dialogHead}>
        <h2 id="product-title">{title}</h2>
        <button
          type="button"
          className="ops-icon"
          disabled={busy}
          onClick={close}
          aria-label={t("Close", "بستن", "تړل")}
        >
          <StaffIcon name="close" />
        </button>
      </header>
      {children}
    </dialog>
  );
}

export function Photo({ refId, large = false }: { refId?: string; large?: boolean }) {
  const [size, cls] = large ? ([102, css.large] as const) : ([44, css.photo] as const);
  return (
    <span className={cls}>
      {refId ? (
        <Image
          unoptimized
          loading="lazy"
          width={size}
          height={size}
          alt=""
          src={backendProxyPath(endpoint + "?photo=" + encodeURIComponent(refId))}
          onError={(e) => {
            e.currentTarget.hidden = true;
          }}
        />
      ) : (
        <StaffIcon name="medicine" size={20} />
      )}
    </span>
  );
}

export function Badges({ item }: { item: Product }) {
  const t = useStaffText(),
    l = labels(t);
  const flags = [
    "inactive",
    "quarantine",
    "expired",
    "expiring",
    "low",
    "pending",
    "review",
    "incomplete",
    "available",
    "out",
  ].filter((k) => item.flags.includes(k));
  return (
    <div className={css.badges}>
      {flags.slice(0, 2).map((k) => (
        <span key={k} data-status={k}>
          {l[k]}
        </span>
      ))}
    </div>
  );
}
