import { marketplaceText, type MarketplaceLocale, type MarketplaceTextKey } from "@/lib/marketplace-copy";
import { cmsText } from "@/lib/cms-locale";
import type { CSSProperties } from "react";
import Image from "next/image";
import Link from "next/link";
import { HeroCarousel } from "@/components/HeroCarousel";
import { MedicineCard } from "@/components/MedicineCard";
import { RecentMedicines } from "@/components/RecentMedicines";
import { MedicineGrid } from "@/components/MedicineGrid";
import { PublicAnnouncements } from "@/components/PublicAnnouncements";
import { State } from "@/components/StoreUI";
import type { publicHomeCms } from "@/lib/public-cms";
import { excludedPackImage, groupMedicineFamilies, manufacturerName, shopperCategories, shopperCategoryLabel,
  categoryName, type MedicineFamily } from "@/lib/storefront";
import type { Category, Manufacturer, Medicine } from "@/lib/types";
import styles from "./MarketplaceHome.module.css";

import { CareHome } from "../design/CareHome";
import { artFor, healthShortcut } from "@/lib/design-copy";
type Campaign = { title: string; detail: string; href: string; image: string; tone?: string };


function CampaignTile({ campaign, locale }: { campaign: Campaign; locale: MarketplaceLocale }) {
  const t = (key: MarketplaceTextKey) => marketplaceText(locale, key);
  return <Link href={campaign.href} className={`${styles.campaign} ${styles[campaign.tone || "cream"]}`}>
    <Image src={campaign.image} alt="" fill sizes="44vw" />
    <span><strong>{campaign.title}</strong><small>{campaign.detail}</small><b aria-hidden="true">{t("view")} {locale === "en" ? "→" : "←"}</b></span>
  </Link>;
}

function Rail({ title, families, tone = "plain", href = "/shop", subtitle, locale }: {
  title: string; families: MedicineFamily[]; tone?: "rose" | "cream" | "green" | "plain";
  href?: string; subtitle?: string; locale: MarketplaceLocale;
}) {
  const t = (key: MarketplaceTextKey) => marketplaceText(locale, key);
  if (!families.length) return null;

  return <section data-home-shelf={title} style={{"--shelf-columns": Math.min(families.length,6)} as CSSProperties} aria-label={title} className={`${styles.rail} ${styles[tone]}`}>
    <header className={styles.railHeading}>

      <h2>{title}</h2>{subtitle && <p>{subtitle}</p>}
      <Link href={href}>{t("viewAll")} <span aria-hidden="true">{locale === "en" ? "→" : "←"}</span></Link>
    </header>
    <MedicineGrid>
      {families.map(family => <MedicineCard key={family.code} medicine={family.medicine} presentation="marketplace" />)}
    </MedicineGrid>
  </section>;
}

export function MarketplaceHome({ cms, medicines, manufacturers, locale, departments = [], categories = [], photographed = [], offers = [] }: {
  cms: Awaited<ReturnType<typeof publicHomeCms>>; medicines: Medicine[];
  departments?: readonly (typeof shopperCategories)[number][]; categories?: Category[]; manufacturers: Manufacturer[]; locale: MarketplaceLocale; photographed?: Medicine[]; offers?: Medicine[];
}) {
  const t = (key: MarketplaceTextKey) => marketplaceText(locale, key);
  const campaigns: Campaign[] = [
  { title: t("sendPrescription"), detail: t("privateReview"), href: "/prescriptions/upload", image: "/campaigns/WEB-022_Prescription-Support_Campaign-Banner.webp", tone: "blue" },
  { title: t("vitamins"), detail: t("currentRange"), href: "/collections/daily-supplements", image: "/campaigns/WEB-021_Daily-Wellness_Campaign-Banner.webp", tone: "cream" },
  { title: t("pharmacyWithYou"), detail: t("browseAndroid"), href: "/app", image: "/app/APP-01_Hero_Dual_Phones.png", tone: "navy" },
  { title: t("browsePharmacy"), detail: t("findByCategory"), href: "/categories", image: "/campaigns/WEB-023_Pharmacy-Essentials_Campaign-Banner.webp", tone: "rose" }
];
  const families = groupMedicineFamilies(medicines);
  const used = new Set<string>();
  const take = (source: MedicineFamily[], count: number) => {
    const selected = source.filter(family => !used.has(family.code)).slice(0, count);
    selected.forEach(family => used.add(family.code));
    return selected;
  };
  const suitable = (m: Medicine) => !!m.retail?.image_url &&
    !excludedPackImage(m.retail.image_kind, m.retail.thumbnail_url, m.retail.detail_image_url, m.retail.image_url) && !m.prescription_required &&
    (m.dispensing_status === "non_prescription" || m.demo_purchase_mode === "standard");
  const candidates = groupMedicineFamilies(photographed.filter(suitable));
  const cmsFamilies = groupMedicineFamilies(cms.featuredMedicines.map(item => item.medicine).filter(suitable));
  const curated = candidates.filter(f => f.medicine.retail?.curated);
  const promotions = take(groupMedicineFamilies(offers.filter(m => suitable(m) && m.pricing?.promotion_id)), 6);
  const featured = take(cmsFamilies.length ? cmsFamilies : curated, 3);
  const supplements = take(candidates.filter(f => f.medicine.shopper_category === "vitamins-supplements"), 3);
  const nonRx = take([...candidates, ...families.filter(f => !candidates.some(c => c.code === f.code))]
    .filter(f => suitable(f.medicine) && f.medicine.dispensing_status === "non_prescription"), 6);
  const everyday = nonRx.length ? nonRx : take(candidates.filter(f =>
    f.medicine.demo_purchase_mode === "standard" && f.medicine.shopper_category === "vitamins-supplements"), 3);
  const catalog = take(groupMedicineFamilies([...photographed,...medicines]), 6);
  const needs = departments.map(c=>({key:c.slug,label:shopperCategoryLabel(c,locale),image:c.image,art:artFor(c.slug),href:`/shop?shopper_category=${c.slug}`}));
  const groups=[...needs, ...["pain-relief","calcium-channel-blockers-ccbs","kidney-stones"].flatMap(slug=>{const c=categories.find(c=>c.slug===slug);return c?[{key:c.slug,label:healthShortcut(c.slug,locale,categoryName(c,locale)),href:`/categories/${slug}`,art:artFor(slug)}]:[]})];
  const brands = manufacturers.filter(manufacturer => manufacturer.product_count > 0);
  return <div className={styles.home}>
    <PublicAnnouncements locale={locale} announcements={cms.announcements} />
    <CareHome locale={locale} groups={groups}/>
    <div className={styles.content}>
      {families.length ? <>
        <Rail locale={locale} title={t("products")} families={featured} href={!cmsFamilies.length ? "/shop?curated=true" : "/shop"} tone="rose" />
        <div className={styles.fourBanners}>{campaigns.map(campaign => <CampaignTile locale={locale} key={campaign.href} campaign={campaign} />)}</div>
        {promotions.length > 0 && <Rail locale={locale} title={t("offers")} href="/shop?offers=true" families={promotions} />}
        <Rail locale={locale} title={t("vitamins")} href="/collections/daily-supplements" families={supplements} tone="cream" />
        <div className={styles.serviceBanners}>
          <Link href="/prescription-help"><Image src="/icons/ICON-005_Prescription-Upload.webp" alt="" width={65} height={65} /><span><strong>{t("haveRx")}</strong><small>{t("rxGuideBody")}</small></span><b aria-hidden="true">{locale === "en" ? "→" : "←"}</b></Link>
          <Link href="/delivery-policy"><Image src="/icons/ICON-009_Secure-Checkout.webp" alt="" width={65} height={65} /><span><strong>{t("delivery")}</strong><small>{t("deliveryBody")}</small></span><b aria-hidden="true">{locale === "en" ? "→" : "←"}</b></Link>
          <Link href="/account/orders"><Image src="/icons/ICON-002_Account.webp" alt="" width={65} height={65} /><span><strong>{t("orders")}</strong><small>{t("ordersBody")}</small></span><b aria-hidden="true">{locale === "en" ? "→" : "←"}</b></Link>
        </div>
        <Rail locale={locale} title={t(nonRx.length ? "nonRx" : "dailyCare")} families={everyday} tone="green" href={nonRx.length ? "/collections/everyday-care" : "/collections/daily-supplements"} />
        <Rail locale={locale} title={t("moreMedicines")} families={catalog}/>
      </> : <State kind="error" title="unavailable" body="connection" />}

      {needs.length > 0 && <section className={styles.discovery} aria-label={t("pharmacyCategories")}>
        <div className={styles.smallHeading}><h2>{t("browsePharmacy")}</h2><Link href="/categories">{t("allCategories")} {locale === "en" ? "→" : "←"}</Link></div>
        <div>{needs.map(need => <Link href={need.href} key={need.key}><span><Image src={need.image} alt="" fill sizes="76px" /></span><strong>{need.label}</strong></Link>)}</div>
      </section>}

      <div className={styles.twoBanners}>
        <CampaignTile locale={locale} campaign={nonRx.length ? { title: t("dailyCare"), detail: t("nonRx"), href: "/collections/everyday-care", image: "/campaigns/WEB-024_Home-and-Family_Campaign-Banner.webp", tone: "cream" } : campaigns[1]} />
        <CampaignTile locale={locale} campaign={{ ...campaigns[0], title: t("privatePrescription"), detail: t("sendClearPhoto") }} />
      </div>

      {cms.heroes.length>0 && <section aria-label={t("offers")} className={styles.hero}><HeroCarousel slides={cms.heroes}/></section>}
      {brands.length > 0 && <section className={styles.brands} aria-label={t("manufacturers")}>
          <div className={styles.smallHeading}><h2>{t("manufacturers")}</h2><Link href="/manufacturers">{t("viewAll")} {locale === "en" ? "→" : "←"}</Link></div>
          <div>{brands.slice(0, 8).map(brand => <Link href={`/manufacturers/${encodeURIComponent(brand.name)}`} key={brand.id}>
            {brand.logo_url ? <Image src={brand.logo_url} alt="" width={75} height={35} /> : <bdi>{manufacturerName(brand, locale)}</bdi>}
          </Link>)}</div>
        </section>}
      <RecentMedicines excludeFamilies={[...used]}/>
      <section className={styles.helpGrid} aria-label={t("services")}>
        {[
          { title: t("rxPharmacy"), links: [[t("rx"), "/prescriptions/upload"], [t("myPrescriptions"), "/account/prescriptions"], [t("rxHelp"), "/prescription-help"]] },
          { title: t("shoppingOrders"), links: [[t("searchProducts"), "/shop"], [t("cart"), "/cart"], [t("delivery"), "/delivery-policy"]] },
          { title: t("yourAccount"), links: [[t("signIn"), "/login"], [t("orders"), "/account/orders"], [t("myAddresses"), "/account/addresses"]] },
          { title: t("answers"), links: [[t("shoppingHelp"), "/help"], [t("faq"), "/faq"], [t("contactUs"), "/contact"]] }
        ].map(group => <div key={group.title}><h2>{group.title}</h2>{group.links.map(([label, href]) => <Link href={href} key={href}>{label}<span aria-hidden="true">{locale === "en" ? "→" : "←"}</span></Link>)}</div>)}
      </section>

      {cms.articles.length > 0 && <section className={styles.articles} aria-label={t("healthArticles")}>
        {cms.articles.map(article => <Link href={`/health/${article.slug}`} key={article.id}>{cmsText(article.title, article.title_dari, locale)}<span aria-hidden="true">{locale === "en" ? "→" : "←"}</span></Link>)}
      </section>}

      <Link href="/app" className={styles.appBar}>
        <Image src="/brand/android-icon.png" alt="" width={44} height={44} />
        <strong>{t("mobileApp")}</strong><span>{t("appBody")}</span><b>{t("getAndroid")} {locale === "en" ? "→" : "←"}</b>
      </Link>
    </div>
  </div>;
}
