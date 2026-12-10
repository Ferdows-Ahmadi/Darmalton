import Link from "next/link";
import type { ReactNode } from "react";
import { customerText } from "@/lib/customer-copy";

import { formatMoney, formatNumber, localizeDigits, productName, textFor, type Locale } from "@/lib/locale";
import { categoryName, dosageFormName, localizedGenericName, manufacturerName } from "@/lib/storefront";
import type { Medicine } from "@/lib/types";
import { ProductPurchase } from "./ProductPurchase";
import { RecordMedicineView } from "./RecentMedicines";
import { activeOffer, retailPack } from "@/lib/storefront";
import { ShareProduct } from "./design/ShareProduct";
import { CareIcon } from "./design/CareIcon";
import { purchaseMode } from "@/lib/storefront";
import { FavoriteButton } from "./FavoriteButton";
import { MedicineMedia } from "./MedicineMedia";
import styles from "./ProductDetail.module.css";

// Presentation only: selection remains a route to the exact server-provided SKU.
export function ProductDetail({ medicine, variants, locale, related }: { medicine: Medicine; variants: Medicine[]; locale: Locale; related?: ReactNode }) {
  const name = productName(medicine, locale);
  const offer = activeOffer(medicine);
  const lang = locale === "en" ? "en" : locale === "fa-AF" ? "fa" : "ps";
  const selected = retailPack(medicine, locale, "detail");
  const generic = medicine.retail?.generic_name?.[lang] ?? localizedGenericName(medicine, locale);
  const manufacturer = medicine.manufacturer ? manufacturerName(medicine.manufacturer, locale) : textFor(locale, "unspecified");
  const pack = localizeDigits(selected.pack || textFor(locale, "unspecified"), locale);
  const selectedStrength = localizeDigits(selected.strength, locale);
  const form = medicine.retail?.form?.[lang] || dosageFormName(medicine, locale);
  const description = medicine.retail ? medicine.retail.description?.[lang] :
    (locale === "en" ? medicine.description : locale === "ps-AF" ? medicine.description_pashto || medicine.description_dari : medicine.description_dari);
  const sourceLabel = medicine.images?.find(image => /(?:SPL exact-NDC display panel|DSLD.*label|dietary supplement label)/i.test(image.alt_text));
  const ingredients = medicine.retail?.source_detail?.ingredients ?? [];
  const choices = variants.map(variant => {
    const form = variant.retail?.form?.[lang] || dosageFormName(variant, locale);
    const strength = retailPack(variant, locale).strength || form;
    const size = retailPack(variant, locale).pack || textFor(locale, "unspecified");
    const exactLabel = variant.retail?.variant_label?.[lang];
    return { variant, form, strength, size, exactLabel, label: (exactLabel || `${strength} · ${size}`).replace(/\s+/g, " ").trim() };
  });
  const seen = new Set<string>();
  const ambiguous = new Set<string>();
  for (const { label } of choices) {
    if (seen.has(label)) ambiguous.add(label);
    seen.add(label);
  }

  return <section className={styles.page}><RecordMedicineView id={medicine.id}/>
    <nav className={styles.breadcrumb} aria-label={customerText(locale, "مسیر صفحه")}>
      <Link href="/">{textFor(locale, "home")}</Link><span aria-hidden="true">/</span>
      <Link href="/shop">{textFor(locale, "backToShop")}</Link><span aria-hidden="true">/</span>
      <span aria-current="page">{name}</span>
    </nav>
    <div className={styles.product}>
      <div className={styles.gallery}><div className="care-detail-tools"><Link href="/shop" aria-label={textFor(locale,"backToShop")}><CareIcon name="back"/></Link><ShareProduct name={name}/></div>
        <div className={styles.image}>
          <FavoriteButton id={medicine.id} name={name}/>
          <MedicineMedia imageUrl={selected.image} form={medicine.dosage_form?.name} alt={`${name} ${selectedStrength}`} fallbackLabel={textFor(locale,"imagePending")} fill sizes="(max-width: 767px) 240px, (max-width: 1199px) 320px, 380px" priority/>
        </div>
        <span className={styles.sku}>{customerText(locale, "کد محصول")} <bdi dir="ltr">{medicine.sku}</bdi></span>
      </div>
      <div className={styles.information}>
        <p className={styles.category}>{medicine.category ? categoryName(medicine.category, locale) : customerText(locale, "دارو")}</p>
        <h1>{name}</h1>
        {generic && generic !== name && <p className={styles.generic}><bdi>{localizeDigits(generic, locale)}</bdi></p>}
        <p className={styles.manufacturer}><span>{customerText(locale, "تولیدکننده")}</span> <bdi>{manufacturer}</bdi></p>
        <div className="care-detail-chips"><span>{textFor(locale, purchaseMode(medicine)==="review"?"pendingReview":purchaseMode(medicine)==="prescription"?"requiresRx":"noPrescription")}</span><span>{textFor(locale,medicine.in_stock?"inStock":"outOfStock")}</span></div><div className={styles.priceRow}>
          <div className={styles.price}><span>{customerText(locale, "قیمت فعلی")}</span><strong>{formatMoney(medicine.price, locale)}</strong>{offer && <small><del>{formatMoney(offer.original, locale)}</del> · {formatNumber(offer.percent, locale)}%</small>}</div>
          <div className={styles.stock}>

            <small>{formatNumber(medicine.available_quantity, locale)} {customerText(locale, "عدد موجود")}</small>
          </div>
        </div>
        {variants.length > 1 && <div className={styles.variants}>
          <strong>{customerText(locale, "مقدار / بسته را انتخاب کنید")}</strong>
          <div>{choices.map(({ variant, form, strength, size, label, exactLabel }) => <Link
            href={`/medicines/${variant.id}`}
            aria-current={variant.id === medicine.id ? "true" : undefined}
            key={variant.id}
          >{exactLabel ? <bdi>{localizeDigits(exactLabel, locale)}</bdi> : <><bdi>{localizeDigits(strength, locale)}</bdi><small>{localizeDigits(size, locale)}</small></>}
            {ambiguous.has(label) && <small>{form && form !== strength && <>{form} · </>}<bdi>{variant.sku}</bdi></small>}
          </Link>)}</div>
        </div>}
        <div className={styles.purchase} data-purchase-bar><strong className="care-action-price">{formatMoney(medicine.price, locale)}</strong>
          <ProductPurchase key={medicine.id} medicine={medicine}/>
        </div>
        <dl className={styles.facts}>
          <div><dt>{textFor(locale, "form")}</dt><dd>{form}</dd></div>
          <div><dt>{customerText(locale, "مقدار")}</dt><dd><bdi>{selectedStrength || textFor(locale, "unspecified")}</bdi></dd></div>
          <div><dt>{textFor(locale, "pack")}</dt><dd>{pack}</dd></div>
          <div><dt>{customerText(locale, "تولیدکننده")}</dt><dd><bdi>{manufacturer}</bdi></dd></div>
        </dl>
      </div>
    </div>
    <section className={styles.description} aria-labelledby="product-information">
      <h2 id="product-information">{customerText(locale, "معلومات محصول")}</h2>
      {description && <details className={styles.ingredients} open><summary>{customerText(locale, "معلومات محصول")}</summary><p>{description}</p></details>}
      {medicine.retail?.use?.[lang] && <details className={styles.ingredients}><summary>{textFor(locale,"productUse")}</summary><p>{medicine.retail.use[lang]}</p></details>}
      {medicine.retail?.storage?.[lang] && <details className={styles.ingredients}><summary>{textFor(locale,"productStorage")}</summary><p>{medicine.retail.storage[lang]}</p></details>}
      {ingredients.length > 1 && <details className={styles.ingredients}>
        <summary>{textFor(locale, "declaredIngredients")}</summary>
        <ul>{ingredients.map((ingredient, index) => <li key={index}><bdi>{ingredient}</bdi></li>)}</ul>
      </details>}
      <details className={styles.ingredients}><summary>{textFor(locale,"originalRecord")}</summary>
        <p dir="auto">{[medicine.sku, medicine.strength, medicine.dosage_form.name, medicine.pack_size].filter(Boolean).join(" · ")}</p>
        {sourceLabel && <a className={styles.sourceLink} href={sourceLabel.image_url} target="_blank" rel="noreferrer">{textFor(locale,"sourceLabel")}</a>}
      </details>
    </section>
    {related}
  </section>;
}
