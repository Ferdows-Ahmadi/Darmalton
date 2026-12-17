// Adapted from Hesam Peyvandi's Persian Shop home, hero, categories and info sections.
// See public/licenses/persian-shop.txt. All catalogue facts are supplied by Django.
import Image from "next/image";
import Link from "next/link";
import type { Locale } from "@/lib/locale";
import { marketplaceText } from "@/lib/marketplace-copy";
import { isOrderingOpen } from "@/lib/storefront-policy";
import { cmsText } from "@/lib/cms-locale";
import { HeroCarousel } from "@/components/HeroCarousel";
import { MedicineCard } from "@/components/MedicineCard";
import { PublicAnnouncements } from "@/components/PublicAnnouncements";
import { State } from "@/components/StoreUI";
import type { publicHomeCms } from "@/lib/public-cms";
import {
  excludedPackImage,
  groupMedicineFamilies,
  manufacturerName,
  categoryName,
  type MedicineFamily,
} from "@/lib/storefront";
import type { Category, Manufacturer, Medicine } from "@/lib/types";
import { CareIcon } from "../design/CareIcon";
import { AppPromotion } from "./AppPromotion";

function copy(locale: Locale) {
  return (fa: string, ps: string, en: string) =>
    locale === "en" ? en : locale === "ps-AF" ? ps : fa;
}

function HeroSection({ locale }: { locale: Locale }) {
  const t = copy(locale);
  const open = isOrderingOpen();
  return (
    <section className="ps-hero">
      <div className="ps-width">
        <div className="ps-lead">
          <span className="ps-kicker">
            <span aria-hidden="true">✦</span>{" "}
            {t(
              "دواخانه آنلاین درملتون",
              "درملتون، آنلاین درملتون",
              "Darmalton online pharmacy",
            )}
          </span>
          <h1>
            {t(
              "دوا و محصولات صحی،",
              "درمل او روغتیايي توکي،",
              "Everyday care,",
            )}{" "}
            <span>
              {t("همه در یک‌جا", "ټول په یوه ځای کې", "all in one place")}
            </span>
          </h1>
          <p>
            {t(
              "دوای مورد نیازتان را پیدا کنید، مشخصات هر بسته را ببینید و گزینه‌های دلخواه‌تان را ذخیره کنید.",
              "د خپلې اړتیا درمل ومومئ، د هرې بستې معلومات وګورئ او د خپلې خوښې درمل خوندي کړئ.",
              "Find medicines and health essentials, check the details of each pack and save your favorites.",
            )}
          </p>
          <div className="ps-actions">
            <Link className="ps-button" href="/shop">
              {t("دیدن محصولات", "توکي وګورئ", "Browse products")}{" "}
              <span aria-hidden="true">{locale === "en" ? "→" : "←"}</span>
            </Link>
            <Link
              className="ps-button ps-outline"
              href={open ? "/prescriptions/upload" : "/prescription-help"}
            >
              <CareIcon name="rx" size={20} />
              {open
                ? t("ارسال نسخه", "نسخه ولېږئ", "Send prescription")
                : t("راهنمای نسخه", "د نسخې لارښود", "Prescription guide")}
            </Link>
          </div>
        </div>
        <div className="ps-hero-art">
          <Image
            src="/shop/pharmacy.webp"
            alt=""
            width={1080}
            height={864}
            sizes="(max-width: 700px) 74vw, (max-width:1200px) 43vw, 504px"
            priority
          />
        </div>
      </div>
    </section>
  );
}

const symbols = {
  heart:
    "M20.5 5.6a5.2 5.2 0 0 0-7.5 0l-1 1-1-1a5.2 5.2 0 1 0-7.5 7.2L12 21l8.5-8.2a5.2 5.2 0 0 0 0-7.2ZM4 12h5l2-3 2 6 2-3h5",
  pain: "M13.5 2 4 14h7l-1 8 10-13h-7.5z",
  vitamins:
    "M6 7h12a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2Zm1-4h10v4H7zM9 14.5h6M12 11.5v6",
  digestive:
    "M9 2v5c0 1 1 2 2 2 1-4 5-6 8-3 4 4 2 12-3 14-3 1-5 0-7-1-2-1-3 1-3 3M5 2v5c0 3 2 5 5 6-1 2-3 1-5 2-2 1-3 4-3 7",
  medicine: "m4 12 8-8a5.7 5.7 0 0 1 8 8l-8 8a5.7 5.7 0 0 1-8-8ZM8 8l8 8",
};
function iconFor(category: Category) {
  const slug = category.slug + " " + category.name.toLowerCase();
  if (/vitamin|supple|iron/.test(slug)) return "vitamins";
  if (/heart|blood|calcium/.test(slug)) return "heart";
  if (/pain|fever/.test(slug)) return "pain";
  if (/digest|stomach/.test(slug)) return "digestive";
  return "medicine";
}
function CategoriesSection({
  categories,
  locale,
}: {
  categories: Category[];
  locale: Locale;
}) {
  const list = Array.from(
    new Map(categories.map((c) => [iconFor(c), c] as const).reverse()).values(),
  )
    .reverse()
    .slice(0, 4);
  if (!list.length) return null;
  const t = copy(locale);
  return (
    <section className="ps-categories ps-width">
      <h2>{t("دسته‌بندی محصولات", "د توکو کټګورۍ", "Shop by category")}</h2>
      <div className="ps-category-grid">
        {list.map((cat) => (
          <Link
            key={cat.id}
            href={`/categories/${encodeURIComponent(cat.slug)}`}
          >
            <span>
              <svg
                width="30"
                height="30"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="1.65"
                strokeLinejoin="round"
                strokeLinecap="round"
                aria-hidden="true"
              >
                <path d={symbols[iconFor(cat)]} />
              </svg>
            </span>
            <strong>{categoryName(cat, locale)}</strong>
          </Link>
        ))}
      </div>
    </section>
  );
}

export function ProductGrid({
  title,
  href,
  families,
  locale,
}: {
  title: string;
  href: string;
  families: MedicineFamily[];
  locale: Locale;
}) {
  if (!families.length) return null;
  return (
    <section className="ps-products" data-home-shelf={href}>
      <div className="ps-heading">
        <h2>{title}</h2>
        <Link href={href}>
          {marketplaceText(locale, "viewAll")}{" "}
          <span aria-hidden="true">{locale === "en" ? "→" : "←"}</span>
        </Link>
      </div>
      <div className="ps-products-grid" data-count={families.length}>
        {families.map((family) => (
          <MedicineCard key={family.code} medicine={family.medicine} />
        ))}
      </div>
    </section>
  );
}

export function MarketplaceHome({
  cms,
  medicines,
  manufacturers,
  locale,
  categories = [],
  photographed = [],
  offers = [],
  failed = false,
}: {
  cms: Awaited<ReturnType<typeof publicHomeCms>>;
  medicines: Medicine[];
  categories?: Category[];
  manufacturers: Manufacturer[];
  locale: Locale;
  photographed?: Medicine[];
  offers?: Medicine[];
  failed?: boolean;
}) {
  const t = copy(locale);
  const used = new Set<string>();
  const take = (source: MedicineFamily[], count: number) => {
    const selected = source.filter((f) => !used.has(f.code)).slice(0, count);
    selected.forEach((f) => used.add(f.code));
    return selected;
  };
  const hasPackPhoto = (m: Medicine) =>
    !!m.retail?.image_url &&
    !excludedPackImage(
      m.retail.image_kind,
      m.retail.thumbnail_url,
      m.retail.detail_image_url,
      m.retail.image_url,
    );
  const suitable = (m: Medicine) =>
    hasPackPhoto(m) &&
    !m.prescription_required &&
    m.dispensing_status === "non_prescription";
  const candidates = groupMedicineFamilies(photographed.filter(suitable));
  const cmsFamilies = groupMedicineFamilies(
    cms.featuredMedicines.map((item) => item.medicine).filter(suitable),
  );
  const recommended = take(
    groupMedicineFamilies(cms.recommended.map(({medicine})=>medicine).filter(suitable)),
    4,
  );
  const promotions = take(
    groupMedicineFamilies(
      offers.filter((m) => suitable(m) && m.pricing?.promotion_id),
    ),
    4,
  );
  const featured = take(
    cmsFamilies.length
      ? cmsFamilies
      : candidates.filter((f) => f.medicine.retail?.curated),
    4,
  );
  const supplements = take(
    candidates.filter(
      (f) => f.medicine.shopper_category === "vitamins-supplements",
    ),
    4,
  );
  const nonRx = take(
    groupMedicineFamilies([...photographed, ...medicines].filter(suitable)),
    4,
  );
  // Older catalogues can return no results for retail_image even when
  // uploaded photos exist on the regular listing. Keep the same exact pack.
  const remaining = groupMedicineFamilies([...photographed, ...medicines]);
  const catalog = take(
    [
      ...remaining.filter((family) => hasPackPhoto(family.medicine)),
      ...remaining.filter((family) => !hasPackPhoto(family.medicine)),
    ],
    8,
  );
  const brands = manufacturers.filter((m) => m.product_count > 0).slice(0, 6);
  return (
    <div className="ps-home">
      <PublicAnnouncements locale={locale} announcements={cms.announcements} />
      <HeroSection locale={locale} />
      <CategoriesSection categories={categories} locale={locale} />
      <div className="ps-width ps-sections">
        {cms.heroes.length > 0 && (
          <div className="ps-campaigns">
            <HeroCarousel slides={cms.heroes} />
          </div>
        )}
        {failed && !catalog.length && !featured.length && !nonRx.length && (
          <State kind="error" title="unavailable" body="connection" />
        )}
        <ProductGrid
          locale={locale}
          title={marketplaceText(locale, "products")}
          families={featured}
          href="/shop"
        />
        <ProductGrid
          locale={locale}
          title={marketplaceText(locale, "offers")}
          families={promotions}
          href="/shop?offers=true"
        />
        {cms.secondary.length>0&&<div className="ps-campaigns"><HeroCarousel slides={cms.secondary}/></div>}
        <ProductGrid
          locale={locale}
          title={locale==="en"?"Recommended":locale==="ps-AF"?"وړاندیز شوي":"پیشنهادی"}
          families={recommended}
          href="/shop"
        />
        <ProductGrid
          locale={locale}
          title={marketplaceText(locale, "vitamins")}
          families={supplements}
          href="/collections/daily-supplements"
        />
        <ProductGrid
          locale={locale}
          title={
            isOrderingOpen()
              ? marketplaceText(locale, "nonRx")
              : t("فهرست دواها", "د درملو لېست", "Medicine catalogue")
          }
          families={nonRx}
          href={isOrderingOpen() ? "/collections/everyday-care" : "/shop"}
        />
        <AppPromotion locale={locale} />
        <ProductGrid
          locale={locale}
          title={marketplaceText(locale, "moreMedicines")}
          families={catalog}
          href="/shop"
        />
        <nav
          className="ps-services"
          aria-label={t(
            "خدمات دواخانه",
            "د درملتون خدمتونه",
            "Pharmacy services",
          )}
        >
          <Link href="/favorites">
            <CareIcon name="heart" />
            {t("دواهای دلخواه", "د خوښې درمل", "Your favorites")}
          </Link>
          <Link href="/orders">
            <CareIcon name="orders" />
            {t("پیگیری سفارش", "فرمایش وڅارئ", "Track an order")}
          </Link>
          <Link href="/account/support">
            <CareIcon name="support" />
            {t("تماس با پشتیبانی", "له ملاتړ سره اړیکه", "Customer support")}
          </Link>
        </nav>
        {cms.articles.length > 0 && (
          <section className="ps-articles">
            <h2>{marketplaceText(locale, "healthArticles")}</h2>
            {cms.articles.map((article) => (
              <Link href={`/health/${article.slug}`} key={article.id}>
                {cmsText(article.title, article.title_dari, locale, article.title_pashto)}
                <span aria-hidden="true">{locale === "en" ? "→" : "←"}</span>
              </Link>
            ))}
          </section>
        )}
        <section className="ps-questions">
          <h2>{t("پرسش‌های رایج", "عامې پوښتنې", "Common questions")}</h2>
          <details>
            <summary>
              {t(
                "چطور بستهٔ درست دوا را پیدا کنم؟",
                "د درملو سمه بسته څنګه پیدا کړم؟",
                "How do I find the right pack?",
              )}
            </summary>
            <p>
              {t(
                "نام دوا را جستجو کنید و مقدار، شکل دوا و تعداد داخل بسته را در صفحهٔ محصول ببینید.",
                "د درملو نوم ولټوئ او د توکي په پاڼه کې یې اندازه، بڼه او د بستې شمېر وګورئ.",
                "Search by medicine name and check the strength, form and pack size on the details page.",
              )}
            </p>
          </details>
          <details>
            <summary>
              {t(
                "کدام دواها نسخه می‌خواهند؟",
                "کوم درمل نسخې ته اړتیا لري؟",
                "Which medicines require a prescription?",
              )}
            </summary>
            <p>
              {t(
                "در صفحهٔ دوا به نشان «نیاز به نسخه» توجه کنید. اگر مطمئن نیستید، از فارمسست بپرسید.",
                "د درملو پر پاڼه د نسخې نښه وګورئ. که ډاډه نه یاست، له درمل جوړونکي وپوښتئ.",
                "Look for the prescription label on the pack page. If you’re unsure, ask a pharmacist.",
              )}{" "}
              <Link href="/prescription-help">
                {marketplaceText(locale, "view")}
              </Link>
            </p>
          </details>
        </section>
        {brands.length > 0 && (
          <section className="ps-brands">
            <div className="ps-heading">
              <h2>{marketplaceText(locale, "manufacturers")}</h2>
              <Link href="/manufacturers">
                {marketplaceText(locale, "viewAll")}
              </Link>
            </div>
            <div>
              {brands.map((brand) => (
                <Link
                  key={brand.id}
                  href={`/manufacturers/${encodeURIComponent(brand.name)}`}
                >
                  <bdi>{manufacturerName(brand, locale)}</bdi>
                </Link>
              ))}
            </div>
          </section>
        )}
      </div>
    </div>
  );
}
