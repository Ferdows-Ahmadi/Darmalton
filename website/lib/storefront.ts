import type { Locale } from "./locale";
import type { Category, Manufacturer, Medicine, PackSnapshot } from "./types";

export const shopperCategories = [
  {
    slug: "medicines",
    image: "/categories/WEB-025_Category_Medicines.webp",
    labels: ["Medicines", "داروها", "درمل"]
  },
  {
    slug: "vitamins-supplements",
    image: "/categories/WEB-026_Category_Vitamins-and-Supplements.webp",
    labels: ["Vitamins & supplements", "ویتامین‌ها و مکمل‌ها", "ویټامینونه او بشپړوونکي"]
  },
  {
    slug: "personal-care",
    image: "/categories/WEB-027_Category_Personal-Care.webp",
    labels: ["Personal care", "مراقبت شخصی", "شخصي پاملرنه"]
  },
  {
    slug: "baby-care",
    image: "/categories/WEB-028_Category_Baby-Care.webp",
    labels: ["Baby care", "مراقبت کودک", "د ماشوم پاملرنه"]
  },
  {
    slug: "medical-devices",
    image: "/categories/WEB-029_Category_Medical-Devices.webp",
    labels: ["Medical devices", "تجهیزات طبی", "طبي وسایل"]
  },
  {
    slug: "skin-care",
    image: "/categories/WEB-030_Category_Skin-Care.webp",
    labels: ["Skin care", "مراقبت پوست", "د پوستکي پاملرنه"]
  }
] as const;

export type ShopperCategorySlug = (typeof shopperCategories)[number]["slug"];

function localeIndex(locale: Locale) {
  return locale === "en" ? 0 : locale === "fa-AF" ? 1 : 2;
}

export function shopperCategoryLabel(
  category: (typeof shopperCategories)[number],
  locale: Locale
) {
  return category.labels[localeIndex(locale)];
}

// Navigation labels only. Supplied Pashto names and all pack identifiers take priority.
const pashtoCategory = new Map([
  ["antibiotics", "انټي بیوټیکونه"],
  ["stomach-digestive", "معده او هاضمه"],
  ["iron-blood-supplements", "د اوسپنې او وینې بشپړوونکي"],
  ["kidney-urinary-health", "د پښتورګو او ادرار روغتیا"],
  ["vitamins-supplements", "ویټامینونه او بشپړوونکي"],
  ["pain-relief-fever", "د درد کمول او تبه"],
  ["heart-blood-pressure", "زړه او د وینې فشار"],
  ["brain-nervous-system", "مغز او عصبي سیستم"],
  ["appetite-nutrition", "اشتها او تغذیه"],
  ["womens-health", "د ښځو روغتیا"]
]);

export function categoryName(category: Category, locale: Locale) {
  if (locale === "en") return category.name;
  if (locale === "ps-AF") return category.name_pashto || pashtoCategory.get(category.slug) || category.name_dari || category.name;
  return category.name_dari || category.name;
}

export function manufacturerName(manufacturer: Manufacturer, locale: Locale) {
  if (locale === "en") return manufacturer.name;
  if (locale === "ps-AF") {
    return manufacturer.name_pashto || manufacturer.name_dari || manufacturer.name;
  }
  return manufacturer.name_dari || manufacturer.name;
}

const dosageTranslations: Record<string, [string, string]> = {
  tablet: ["قرص", "ګولۍ"],
  tablets: ["قرص", "ګولۍ"],
  capsule: ["کپسول", "کپسول"],
  capsules: ["کپسول", "کپسول"],
  syrup: ["شربت", "شربت"],
  suspension: ["سوسپانسیون", "تعلیق"],
  vial: ["ویال", "ویال"],
  injection: ["تزریق", "ستنه"],
  cream: ["کریم", "کریم"],
  ointment: ["مرهم", "مرهم"],
  gel: ["ژل", "جیل"],
  drops: ["قطره", "څاڅکي"],
  inhaler: ["دستگاه تنفسی", "تنفسي اله"],
  infusion: ["انفیوژن", "انفیوژن"],
  "chewable tablet": ["قرص جویدنی", "ژوول کېدونکې ګولۍ"]
};

export function dosageFormName(medicine: Medicine, locale: Locale) {
  if (locale === "en") return medicine.dosage_form.name;
  const supplied = locale === "ps-AF"
    ? medicine.dosage_form.name_pashto || medicine.dosage_form.name_dari
    : medicine.dosage_form.name_dari;
  if (supplied) return supplied;
  const translated = dosageTranslations[medicine.dosage_form.name.trim().toLowerCase()];
  return translated?.[locale === "fa-AF" ? 0 : 1] || medicine.dosage_form.name;
}

export function retailFormName(medicine: Medicine, locale: Locale) {
  const form = medicine.retail?.form?.[locale === "en" ? "en" : locale === "fa-AF" ? "fa" : "ps"];
  // Some feeds repeat the English fallback despite a localized exact dosage form.
  if (locale !== "en" && form && form.trim().toLowerCase() === medicine.dosage_form?.name?.trim().toLowerCase()) {
    const translation = locale === "ps-AF" ? medicine.dosage_form.name_pashto : medicine.dosage_form.name_dari;
    if (translation) return translation;
  }
  return form || dosageFormName(medicine, locale);
}

// Regulatory pack descriptions use dose forms, packaging qualifiers and nested quantities.
const packageTerms: [RegExp, string, string][] = [
  [/\borganic vegan capsules?\b(?:\(s\))?/gi, "کپسول گیاهی ارگانیک", "عضوي نباتي کپسول"],
  [/\bliquid veggie softgels?\b(?:\(s\))?/gi, "کپسول نرم گیاهی مایع", "مایع نباتي نرم کپسول"],
  [/\b(?:veggie|vegetarian) softgels?\b(?:\(s\))?/gi, "کپسول نرم گیاهی", "نباتي نرم کپسول"],
  [/\b(?:(?:veggie|vegetarian) capsules?|vegetable caps?|v-caps?)\b(?:\(s\))?/gi, "کپسول گیاهی", "نباتي کپسول"],
  [/\bvegetarian tablets?\b(?:\(s\))?/gi, "قرص گیاهی", "نباتي ګولۍ"],
  [/\bpremium tablets?\b(?:\(s\))?/gi, "قرص ممتاز", "ممتازه ګولۍ"],
  [/\bcoated tablets?\b(?:\(s\))?/gi, "قرص روکش‌دار", "پوښ لرونکې ګولۍ"],
  [/\bpharmacy bulk package\b/gi, "بستهٔ عمدهٔ داروخانه", "د درملتون عمده بسته"],
  [/\bretail packs?\b/gi, "بسته فروش", "پرچون بسته"],
  [/\bfilm coated\b/gi, "با روکش نازک", "نری پوښ لرونکی"],
  [/\bsugar coated\b/gi, "با روکش قندی", "قندي پوښ لرونکی"],
  [/\bgelatin coated\b/gi, "با روکش ژلاتینی", "جلاتیني پوښ لرونکی"],
  [/\bcoated\b/gi, "روکش‌دار", "پوښ لرونکی"],
  [/\bdelayed release pellets\b/gi, "دانه‌های دیررهش", "د ځنډني ازادېدو دانې"],
  [/\bdelayed release\b/gi, "دیررهش", "ځنډنی ازادېدونکی"],
  [/\bextended release\b/gi, "آهسته‌رهش", "اوږدمهاله ازادېدونکی"],
  [/\bsingle-dose\b/gi, "تک‌دوز", "یو دوز"],
  [/\bmulti-dose\b/gi, "چنددوز", "څو دوزه"],
  [/\bunit-dose\b/gi, "دوز واحد", "یو دوز"],
  [/\bfor solution\b/gi, "برای تهیهٔ محلول", "د محلول جوړولو لپاره"],
  [/\blyophilized\b/gi, "خشک‌شده با انجماد", "په یخولو وچ شوی"],
  [/\b(?:fluid ounces?\b(?:\(s\))?|fl\.?\s*oz\b\.?)/gi, "اونس مایع", "مایع اونس"],
  [/\bteaspoons?\b(?:\(s\))?/gi, "قاشق چای‌خوری", "د چای کاشوغه"],
  [/\b(?:tablespoons?|tbsp)\b(?:\(s\))?/gi, "قاشق غذاخوری", "د خوړو کاشوغه"],
  [/\bgrams?\b(?:\(s\))?/gi, "گرام", "ګرام"],
  [/\btablets?\b(?:\(s\))?/gi, "قرص", "ګولۍ"],
  [/\bcapsules?\b(?:\(s\))?/gi, "کپسول", "کپسول"],
  [/\bsoftgels?\b(?:\(s\))?/gi, "کپسول نرم", "نرم کپسول"],
  [/\b(?:gummies|gummy)\b(?:\(ies\))?/gi, "پاستیل", "ژوول کېدونکې ټوټه"],
  [/\bvials?\b/gi, "ویال", "ویال"],
  [/\bbottles?\b/gi, "بوتل", "بوتل"],
  [/\b(?:packs?|packages?|packets?)\b(?:\(s\))?/gi, "بسته", "بسته"],
  [/\bstrips?\b(?:\(s\))?/gi, "ورق", "پټه"],
  [/\bblisters?\b/gi, "بلیستر", "بلیسټر"],
  [/\b(?:ampoules?|ampules?)\b/gi, "امپول", "امپول"],
  [/\bcartons?\b/gi, "کارتن", "کارتن"],
  [/\badministration cards?\b/gi, "کارت مصرف دوا", "د درملو د استعمال کارت"],
  [/\bcases?\b/gi, "جعبهٔ حمل", "د لېږد بکس"],
  [/\b(?:box|boxes)\b/gi, "جعبه", "بکس"],
  [/\bcontainers?\b/gi, "ظرف", "لوښی"],
  [/\btubes?\b/gi, "تیوب", "ټیوب"],
  [/\btrays?\b/gi, "سینی", "پتنوس"],
  [/\bcans?\b/gi, "قوطی", "قوطی"],
  [/\bcups?\b/gi, "پیاله", "پیاله"],
  [/\bbags?\b/gi, "کیسه", "کڅوړه"],
  [/\bpouch(?:es)?\b/gi, "پاکت", "پاکټ"],
  [/\bsyringes?\b/gi, "سرنج", "سرنج"],
  [/\bpatch(?:es)?\b/gi, "چسب دارویی", "درملیز چسپ"],
  [/\bsuspensions?\b/gi, "سوسپانسیون", "تعلیق"],
  [/\bdrops?\b(?:\(s\))?/gi, "قطره", "څاڅکي"],
  [/\binfusions?\b/gi, "انفیوژن", "انفیوژن"],
  [/\binjections?\b/gi, "تزریق", "پیچکاري"],
  [/\bpowder\b/gi, "پودر", "پوډر"],
  [/\bplastic\b/gi, "پلاستیکی", "پلاستیکي"],
];

export function localizedPackSize(value: string, locale: Locale) {
  if (locale === "en" || !value) return value;
  let result = value.replace(/(\d)(?=(?:suspensions?|tablets?|capsules?|vials?|bottles?|packs?|drops?|infusions?)\b)/gi, "$1 ");
  for (const [pattern, dari, pashto] of packageTerms) {
    result = result.replace(pattern, locale === "fa-AF" ? dari : pashto);
  }
  // A pack can contain several nested statements separated by a slash.
  return result.replace(/\bin\s+(\d+(?:\.\d+)?\s+[^/]*?\S)(?=\s*(?:\/|$))/gi,
    locale === "fa-AF" ? "در $1" : "په $1 کې");
}

type DisplayStrength = Pick<Medicine, "strength"> & Partial<Pick<Medicine, "generic_name" | "generic_name_dari" | "generic_name_pashto">>;

export function localizedStrength(medicine: DisplayStrength, locale: Locale) {
  const value = medicine.strength;
  if (!value || locale === "en") return value;
  const measurement = value.search(/\b\d/);
  if (measurement < 0) return value;
  const prefix = value.slice(0, measurement);
  const generic = medicine.generic_name?.trim();
  const translated = locale === "fa-AF" ? medicine.generic_name_dari : medicine.generic_name_pashto || medicine.generic_name_dari;
  const name = generic && translated && prefix.trim().toLowerCase() === generic.toLowerCase()
    ? prefix.replace(prefix.trim(), () => translated) : prefix;
  const suffix = localizedPackSize(value.slice(measurement), locale).replace(/\bper\b/gi, locale === "fa-AF" ? "در هر" : "په هر");
  return name + suffix;
}

export function localizedGenericName(medicine: Medicine, locale: Locale) {
  if (locale === "en") return medicine.generic_name;
  if (locale === "ps-AF") {
    return medicine.generic_name_pashto || medicine.generic_name_dari || medicine.generic_name;
  }
  return medicine.generic_name_dari || medicine.generic_name;
}

export function categoryImage(name: string) {
  const normalized = name.toLowerCase();
  const file = /supplement|nutrition|vitamin/.test(normalized)
    ? "WEB-026_Category_Vitamins-and-Supplements"
    : /skin/.test(normalized)
      ? "WEB-030_Category_Skin-Care"
      : /baby/.test(normalized)
        ? "WEB-028_Category_Baby-Care"
        : /device/.test(normalized)
          ? "WEB-029_Category_Medical-Devices"
          : "WEB-025_Category_Medicines";
  return `/categories/${file}.webp`;
}

export type MedicineFamily = {
  code: string;
  medicine: Medicine;
};

export function groupMedicineFamilies(medicines: Medicine[]): MedicineFamily[] {
  const representatives = new Map<string, Medicine>();
  for (const medicine of medicines) {
    const code = medicine.family_code || `sku:${medicine.sku}`;
    const previous = representatives.get(code);
    if (!previous || medicine.sku < previous.sku || (medicine.sku === previous.sku && medicine.id < previous.id)) {
      representatives.set(code, medicine);
    }
  }
  return [...representatives].map(([code, medicine]) => ({ code, medicine }));
}

type HealthNeedPresentation = {
  key: string;
  label: string;
  image: string;
  category: Category;
  href: string;
  filterCategory?: string;
};

const healthNeedRules: {
  key: string;
  pattern: RegExp;
  label: [string, string, string];
  image: string;
  hidden?: boolean;
}[] = [
  { key: "antibiotics", pattern: /^antibiotic$/i, label: ["Antibiotics", "آنتی‌بیوتیک‌ها", "انټي‌بیوټیکونه"], image: "/categories/WEB-025_Category_Medicines.webp" },
  { key: "pain-relief", pattern: /pain relief/i, label: ["Pain relief", "تسکین درد", "د درد ارامول"], image: "/campaigns/WEB-023_Pharmacy-Essentials_Campaign-Banner.webp" },
  { key: "kidney-urinary", pattern: /kidney stones/i, label: ["Kidney & urinary health", "سلامت کلیه و مجاری ادرار", "د پښتورګو او ادرار روغتیا"], image: "/categories/WEB-029_Category_Medical-Devices.webp" },
  { key: "digestive", pattern: /proton pump/i, label: ["Digestive health", "سلامت دستگاه گوارش", "د هاضمې روغتیا"], image: "/categories/WEB-027_Category_Personal-Care.webp" },
  { key: "heart", pattern: /calcium channel blockers/i, label: ["Heart & blood pressure", "قلب و فشار خون", "زړه او د وینې فشار"], image: "/campaigns/WEB-021_Daily-Wellness_Campaign-Banner.webp" },
  { key: "supplements", pattern: /dietary supplement|iron supplement|nutrition|netritional|nutracatical/i, label: ["Nutrition & supplements", "تغذیه و مکمل‌ها", "تغذیه او بشپړوونکي"], image: "/categories/WEB-026_Category_Vitamins-and-Supplements.webp" },
  { key: "internal-only", pattern: /antibacterial|anaerobic bacteria|brain improve|appiteite/i, label: ["", "", ""], image: "", hidden: true }
];

export function shopperHealthNeeds(
  categories: Category[],
  locale: Locale
): HealthNeedPresentation[] {
  const visible = new Map<string, HealthNeedPresentation>();
  for (const category of categories) {
    const rule = healthNeedRules.find((candidate) => candidate.pattern.test(category.name));
    if (!rule || rule.hidden || visible.has(rule.key)) continue;
    visible.set(rule.key, {
      key: rule.key,
      label: rule.label[localeIndex(locale)],
      image: category.image_url || rule.image,
      category,
      href: rule.key === "supplements"
        ? "/shop?shopper_category=vitamins-supplements"
        : `/categories/${category.slug}`,
      filterCategory: rule.key === "supplements" ? undefined : category.slug
    });
  }
  return [...visible.values()];
}

// Older local guest carts and receipts can predate the image_kind field.
// Match the withdrawn image revisions, so a sourced replacement for the same SKU remains eligible.
const retiredPackRevisions = new Set([
  "1f067b15ccf829c237ba5518a60d1aee1152937b0145f91e6aadcb4da723ed90",
  "814936d0da3cf38bfd193d517332089664873a44636f242a99bd33a77fdc6ecd"
]);

// Public photo review, 13 December 2026. Hold only the conflicting source
// image IDs pending pharmacist confirmation. A different photo remains eligible.
const pendingPhotoReview = new Set([
  "e750f0a0-1dd4-4205-9463-eabaeea08938", // MED-0004 30 tablets listed, 10 × 15 shown
  "cb5b70f2-14ed-4934-9757-032516de809d", // MED-0008 Agexi-Clav listed, Amoxi-Clav shown
  "e7bfdb07-a716-4477-8b95-9c3c85293dee", // MED-0009 Agexi-Clav listed, Amoxi-Clav shown
  "f012dc8a-94e1-40f5-a1b0-ac2355397ee8", // MED-0014 4 tablets listed, 5 shown
  "a2b737e4-503e-4f8b-a4a9-e675ccf748d4", // MED-0020 12 tablets listed, 10 shown
  "2ac7e7f9-d216-46b8-96b6-c1c8529de2c8", // MED-0021 Mageston B6 listed, Magstone B6 shown
  "01e646b8-24f3-4c84-8556-e7e689398622", // MED-0029 10 tablets listed, 200 shown
  "8eae8d6a-97a8-4dd1-b9a6-a2c95ddb9835", // MED-0047 Bislari listed, Bisleri shown
  "6dd4e015-f090-4b5d-ba08-e5aa385aeb5f", // MED-0048 Bislari listed, Bisleri shown
  "1d9f9bea-947b-4812-8a4b-ec8c20594e76", // MED-0050 250 mg listed, 500 mg shown
]);

function retiredPackImage(url: string | null | undefined) {
  if (!url) return false;
  try {
    const parsed = new URL(url, "https://darmalton.invalid");
    const photo = parsed.pathname.match(/\/medicine-images\/([a-f0-9-]{36})\/content\/?$/i)?.[1];
    if (photo && pendingPhotoReview.has(photo.toLowerCase())) return true;
    return parsed.searchParams
      .getAll("v").some(revision => retiredPackRevisions.has(revision));
  } catch {
    return false;
  }
}

export function excludedPackImage(kind: string | undefined, ...urls: (string | null | undefined)[]) {
  return kind === "fallback" || kind === "owner-directed prelaunch pack artwork" || urls.some(retiredPackImage);
}

export function retailPack(medicine: Medicine, locale: Locale, size: "thumbnail" | "detail" = "thumbnail") {
  const lang = locale === "en" ? "en" : locale === "fa-AF" ? "fa" : "ps";
  const retail = medicine.retail;
  const image = retail
    ? excludedPackImage(retail.image_kind, retail.thumbnail_url, retail.detail_image_url, retail.image_url)
      ? "" : (size === "detail" ? retail.detail_image_url : retail.thumbnail_url) || retail.image_url || ""
    : retiredPackImage(medicine.image_url) ? "" : medicine.image_url;
  return {
    strength: medicine.retail?.strength[lang] ?? localizedStrength(medicine, locale),
    pack: medicine.retail?.pack[lang] ?? localizedPackSize(medicine.pack_size, locale),
    image,
  };
}

export function snapshotPack(pack: PackSnapshot | null | undefined, locale: Locale, legacy: {medicine_name: string; strength?: string; dosage_form?: string}) {
  const dari = locale === "fa-AF", pashto = locale === "ps-AF";
  return {
    name: (dari && pack?.name_fa) || (pashto && pack?.name_ps) || pack?.name_en || legacy.medicine_name,
    strength: (dari && pack?.strength_fa) || (pashto && pack?.strength_ps) || pack?.strength || legacy.strength || "",
    form: (dari && pack?.dosage_form_fa) || (pashto && pack?.dosage_form_ps) || pack?.dosage_form || legacy.dosage_form || "",
    pack: (dari && pack?.pack_size_fa) || (pashto && pack?.pack_size_ps) || pack?.pack_size || "",
    image: retiredPackImage(pack?.thumbnail_url) ? "" : pack?.thumbnail_url || "",
  };
}

// Catalogue display only. Online ordering still requires eligible, priced stock.
export function stockLabel(medicine: Pick<Medicine, "in_stock" | "pharmacy_in_stock">) {
  if (medicine.pharmacy_in_stock === true) return "pharmacyInStock";
  return medicine.in_stock ? "inStock" : "outOfStock";
}

export function onlineStockBlock(medicine: Pick<Medicine, "pharmacy_in_stock">) {
  return medicine.pharmacy_in_stock === true ? "unavailableOnline" : "outOfStock";
}

// Pending clinical review must never hide a recorded prescription warning.
// This label grants no permission to purchase or dispense.
export function prescriptionLabel(medicine: Medicine) {
  const mode = purchaseMode(medicine);
  if (medicine.prescription_required || mode === "prescription") return "requiresRx";
  return mode === "review" ? "pendingReview" : "noPrescription";
}

export function purchaseMode(medicine: Medicine) {
  if (medicine.dispensing_status !== "prescription" && medicine.dispensing_status !== "non_prescription" && (medicine.dispensing_status !== undefined || medicine.retail)) return "review";
  return medicine.prescription_required || medicine.dispensing_status === "prescription" ? "prescription" : "standard";
}

export function activeOffer(medicine: Medicine) {
  const q = medicine.pricing;
  if (!q?.promotion_id || !q.regular_price || !medicine.price || Number(q.regular_price) <= Number(medicine.price)) return null;
  return { original: q.regular_price, percent: Number(q.discount_percent) };
}
