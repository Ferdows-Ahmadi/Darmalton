"use client";
import Link from "next/link";
import { formatMoney, formatNumber, localizeDigits, productName } from "@/lib/locale";
import { activeOffer, dosageFormName, purchaseMode, retailPack } from "@/lib/storefront";
import type { Medicine } from "@/lib/types";
import { AddToCart } from "./AddToCart";
import { FavoriteButton } from "./FavoriteButton";
import { useLocale } from "./LocaleProvider";
import { MedicineMedia } from "./MedicineMedia";
import styles from "./home/MarketplaceCard.module.css";

export function MedicineCard({ medicine, priority = false, categoryRow=false }: {
  medicine: Medicine; presentation?: "marketplace"; priority?: boolean; categoryRow?:boolean;
}) {
  const { locale, t } = useLocale();
  const name = productName(medicine, locale);
  const { strength, pack, image } = retailPack(medicine, locale);
  const href = `/medicines/${medicine.id}`;
  const offer = activeOffer(medicine);
  const metadata = [...new Set([strength, pack].filter(Boolean))];
  if(categoryRow){const form=medicine.retail?.form?.[locale==="en"?"en":locale==="fa-AF"?"fa":"ps"]||dosageFormName(medicine,locale);if(form&&!metadata.includes(form))metadata.push(form);}
  const dimensions = metadata.map(value => localizeDigits(value, locale));
  return <article className={styles.card} data-category-row={categoryRow || undefined} data-family={medicine.family_code || medicine.sku}>
    <Link prefetch={false} href={href} className={styles.photo}>
      <MedicineMedia imageUrl={image} form={medicine.dosage_form?.name} alt={[name, ...metadata].join(" ")} fill priority={priority}
        sizes="(max-width:767px) 30vw, (max-width:1199px) 160px, 180px" />
      {offer && <span className={styles.offerBadge}>−{formatNumber(offer.percent,locale)}{locale === "en" ? "%" : "٪"}</span>}
    </Link>
    <FavoriteButton id={medicine.id} name={name}/>
    <h3><Link prefetch={false} href={href} title={name}>{name}</Link></h3>
    <p className={styles.variant}>{dimensions.map((value, index) =>
      <span key={value}>{index > 0 && " · "}<bdi>{value}</bdi></span>)}</p>
    <span className={medicine.in_stock ? styles.stock : styles.unavailable}>{t(medicine.in_stock ? "inStock" : "outOfStock")}</span>
    {categoryRow && <small className="care-status">{t(purchaseMode(medicine)==="review"?"pendingReview":purchaseMode(medicine)==="prescription"?"requiresRx":"noPrescription")}</small>}
    <div className={styles.price}><strong>{formatMoney(medicine.price, locale)}</strong>
      {offer && <del>{formatMoney(offer.original, locale)}</del>}
    </div>
    <div className={styles.action}>{medicine.prescription_required && medicine.dispensing_status !== "unverified" && <span className="sr-only">{t("requiresRx")}</span>}<AddToCart medicine={medicine} openDetailsForPrescription/></div>
  </article>;
}
