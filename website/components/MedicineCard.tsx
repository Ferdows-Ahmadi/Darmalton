"use client";
// Adapted from Persian Shop's product-card. All displayed facts refer to the linked pack.
import Link from "next/link";
import { formatMoney, formatNumber, localizeDigits, productName } from "@/lib/locale";
import { activeOffer, categoryName, retailFormName, prescriptionLabel, retailPack, stockLabel } from "@/lib/storefront";
import type { Medicine } from "@/lib/types";
import { FavoriteButton } from "./FavoriteButton";
import { useLocale } from "./LocaleProvider";
import { packIllustration } from "@/lib/pack-illustration";
import { MedicineMedia } from "./MedicineMedia";
import styles from "./MedicineCard.module.css";

export function MedicineCard({ medicine, priority = false, categoryRow = false }: {
  medicine: Medicine; presentation?: "marketplace"; priority?: boolean; categoryRow?: boolean;
}) {
  const { locale, t } = useLocale();
  const name = productName(medicine, locale);
  const { strength, pack, image } = retailPack(medicine, locale);
  const href = `/medicines/${medicine.id}`;
  const offer = activeOffer(medicine);
  const notice = prescriptionLabel(medicine);
  const stock = stockLabel(medicine);
  const form = retailFormName(medicine, locale);
  const category = medicine.category ? categoryName(medicine.category, locale) : form;
  const metadata = Array.from(new Set([strength, pack, categoryRow && category !== form ? form : ""].filter(Boolean)));
  const price = Number(medicine.price) > 0 ? medicine.price : null;

  return <article className={styles.card} data-category-row={categoryRow || undefined} data-family={medicine.family_code || medicine.sku}>
    <FavoriteButton id={medicine.id} name={name}/>
    <Link prefetch={false} href={href} className={styles.product}>
      <div className={styles.photo}>
        <MedicineMedia imageUrl={image} illustration={packIllustration(medicine, image)} form={medicine.dosage_form?.name} alt={[name, ...metadata].join(" ")} fill priority={priority}
          sizes="(max-width:639px) 43vw, (max-width:1023px) 28vw, 220px" />
        {price && offer && <span className={styles.offer}>−{formatNumber(offer.percent,locale)}{locale === "en" ? "%" : "٪"}</span>}
      </div>
      <p className={styles.category}><bdi>{category}</bdi></p>
      <h3 title={name}><bdi>{name}</bdi></h3>
      <p className={styles.variant}>{metadata.map((value, index) =>
        <span key={value}>{index > 0 && " · "}<bdi>{localizeDigits(value, locale)}</bdi></span>)}</p>
      <div className={styles.status}>
        <span data-available={stock !== "outOfStock"}>{t(stock)}</span>
        {notice !== "noPrescription" && <span>{t(notice)}</span>}
      </div>
      <div className={styles.price} data-missing={!price}><strong>{formatMoney(price, locale)}</strong>
        {price && offer && <del>{formatMoney(offer.original, locale)}</del>}
      </div>
    </Link>
  </article>;
}
