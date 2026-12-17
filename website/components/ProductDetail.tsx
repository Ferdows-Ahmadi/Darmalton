import Link from "next/link";
import type { ReactNode } from "react";
import { customerText } from "@/lib/customer-copy";

import { formatMoney, formatNumber, localizeDigits, productName, textFor, type Locale } from "@/lib/locale";
import { categoryName, retailFormName, localizedGenericName, manufacturerName } from "@/lib/storefront";
import type { Medicine } from "@/lib/types";
import { ProductPurchase } from "./ProductPurchase";
import { RecordMedicineView } from "./RecentMedicines";
import { activeOffer, retailPack } from "@/lib/storefront";
import { ShareProduct } from "./design/ShareProduct";
import { isOrderingOpen } from "@/lib/storefront-policy";
import { prescriptionLabel, purchaseMode, stockLabel } from "@/lib/storefront";
import { FavoriteButton } from "./FavoriteButton";
import { packIllustration } from "@/lib/pack-illustration";
import { MedicineMedia } from "./MedicineMedia";
import styles from "./ProductDetail.module.css";

// Persian Shop's detail client adapted to server-selected SKU routes and verified pack facts.
export function ProductDetail({ medicine, variants, locale, related }: { medicine: Medicine; variants: Medicine[]; locale: Locale; related?: ReactNode }) {
  const name = productName(medicine, locale);
  const price = Number(medicine.price) > 0 ? medicine.price : null;
  const offer = price && activeOffer(medicine);
  const mode = purchaseMode(medicine);
  // When ordering is available the purchase panel owns the approval notice.
  const showNotice = isOrderingOpen()
    ? mode === "standard" || (mode === "review" && medicine.prescription_required)
    : mode !== "standard";
  const stock = stockLabel(medicine);
  const lang = locale === "en" ? "en" : locale === "fa-AF" ? "fa" : "ps";
  const selected = retailPack(medicine, locale, "detail");
  const generic = medicine.retail?.generic_name?.[lang] ?? localizedGenericName(medicine, locale);
  const manufacturer = medicine.manufacturer ? manufacturerName(medicine.manufacturer, locale) : textFor(locale, "unspecified");
  const pack = localizeDigits(selected.pack || textFor(locale, "unspecified"), locale);
  const selectedStrength = localizeDigits(selected.strength, locale);
  const form = retailFormName(medicine, locale);
  const description = medicine.retail ? medicine.retail.description?.[lang] :
    (locale === "en" ? medicine.description : locale === "ps-AF" ? medicine.description_pashto || medicine.description_dari : medicine.description_dari);
  const sourceLabel = medicine.images?.find(image => /(?:SPL exact-NDC display panel|DSLD.*label|dietary supplement label)/i.test(image.alt_text));
  const ingredients = medicine.retail?.source_detail?.ingredients ?? [];
  const choices = variants.map(variant => {
    const form = retailFormName(variant, locale);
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
      <Link href="/shop">{textFor(locale, "products")}</Link><span aria-hidden="true">/</span>
      {medicine.category?.slug && <><Link href={`/categories/${encodeURIComponent(medicine.category.slug)}`}>{categoryName(medicine.category, locale)}</Link><span aria-hidden="true">/</span></>}
      <span aria-current="page"><bdi>{name}</bdi></span>
    </nav>
    <div className={styles.product}>
      <div className={styles.gallery}>
        <div className={styles.image}>
          <FavoriteButton id={medicine.id} name={name}/>
          <MedicineMedia imageUrl={selected.image} illustration={packIllustration(medicine, selected.image)} form={medicine.dosage_form?.name} alt={`${name} ${selectedStrength}`} fallbackLabel={textFor(locale,"imagePending")} fill sizes="(max-width: 767px) 86vw, (max-width: 1199px) 44vw, 560px" priority/>
        </div>
        <div className={styles.sku}><span>{customerText(locale, "کد محصول")} <bdi dir="ltr">{medicine.sku}</bdi></span><ShareProduct name={name}/></div>
      </div>
      <div className={styles.information}>
        <p className={styles.category}>{medicine.category ? categoryName(medicine.category, locale) : customerText(locale, "دارو")}</p>
        <h1><bdi>{name}</bdi></h1>
        {generic && generic !== name && <p className={styles.generic}><bdi>{localizeDigits(generic, locale)}</bdi></p>}
        <div className={styles.status}>
          {showNotice && (
            <span>{textFor(locale, prescriptionLabel(medicine))}</span>
          )}
          <span data-available={stock !== "outOfStock"}>{textFor(locale, stock)}
            {medicine.in_stock && medicine.available_quantity > 0 && <> · {formatNumber(medicine.available_quantity, locale)} {customerText(locale, "عدد موجود")}</>}
          </span>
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
        <div className={styles.price} data-missing={!price}>
          <strong>{formatMoney(price, locale)}</strong>
          {offer && <small><del>{formatMoney(offer.original, locale)}</del> · {formatNumber(offer.percent, locale)}{locale === "en" ? "%" : "٪"}</small>}
        </div>
        <div className={styles.purchase} data-purchase-bar>
          <ProductPurchase key={medicine.id} medicine={medicine}/>
        </div>
        <dl className={styles.facts}>
          <div><dt>{textFor(locale, "form")}</dt><dd><bdi>{form || textFor(locale, "unspecified")}</bdi></dd></div>
          <div><dt>{customerText(locale, "مقدار")}</dt><dd><bdi>{selectedStrength || textFor(locale, "unspecified")}</bdi></dd></div>
          <div><dt>{textFor(locale, "pack")}</dt><dd>{pack}</dd></div>
          <div><dt>{customerText(locale, "تولیدکننده")}</dt><dd><bdi>{manufacturer}</bdi></dd></div>
        </dl>
      </div>
    </div>
    <details className={styles.description} aria-labelledby="product-information">
      <summary id="product-information">{customerText(locale, "معلومات محصول")}</summary>
      {description && <p className={styles.summary}>{description}</p>}
      {medicine.retail?.use?.[lang] && <div className={styles.ingredients}><strong>{textFor(locale,"productUse")}</strong><p>{medicine.retail.use[lang]}</p></div>}
      {medicine.retail?.storage?.[lang] && <div className={styles.ingredients}><strong>{textFor(locale,"productStorage")}</strong><p>{medicine.retail.storage[lang]}</p></div>}
      {ingredients.length > 1 && <div className={styles.ingredients}>
        <strong>{textFor(locale, "declaredIngredients")}</strong>
        <ul>{ingredients.map((ingredient, index) => <li key={index}><bdi>{ingredient}</bdi></li>)}</ul>
      </div>}
      <div className={styles.ingredients}><strong>{textFor(locale,"originalRecord")}</strong>
        <p dir="auto">{[medicine.sku, medicine.strength, medicine.dosage_form.name, medicine.pack_size].filter(Boolean).join(" · ")}</p>
        {sourceLabel && <a className={styles.sourceLink} href={sourceLabel.image_url} target="_blank" rel="noreferrer">{textFor(locale,"sourceLabel")}</a>}
      </div>
    </details>
    {related}
  </section>;
}
