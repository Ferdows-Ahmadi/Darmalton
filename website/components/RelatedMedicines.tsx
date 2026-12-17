import { textFor, type Locale } from "@/lib/locale";
import { publicApi } from "@/lib/server-api";
import { groupMedicineFamilies } from "@/lib/storefront";
import type { Medicine, PageResult } from "@/lib/types";
import { MedicineCard } from "./MedicineCard";
import { MedicineGrid } from "./MedicineGrid";
import styles from "./ProductDetail.module.css";

export async function RelatedMedicines({ medicine, locale }: { medicine: Medicine; locale: Locale }) {
  const skus = [...new Set(medicine.retail?.related_skus || [])].slice(0, 6);
  if (!skus.length && medicine.shopper_category) {
    const query = new URLSearchParams({shopper_category:medicine.shopper_category,page_size:"20"});
    const page = await publicApi<PageResult<Medicine>>("medicines/?"+query).catch(()=>null);
    const cards=groupMedicineFamilies((page?.results??[]).filter(row=>row.id!==medicine.id && row.shopper_category===medicine.shopper_category &&
       (!medicine.family_code || row.family_code!==medicine.family_code) && Number(row.price)>0)).slice(0,6);
    if (!cards.length) return null;
    return <section className={styles.related}><h2>{locale==="en"?"Explore this category":locale==="fa-AF"?"محصولات دیگر این دسته":"د دې برخې نور محصولات"}</h2>
     <MedicineGrid>{cards.map(({code,medicine:other})=><MedicineCard key={code} medicine={other}/>)}</MedicineGrid></section>;
  }
  if (!skus.length) return null;
  const matched = await Promise.all(skus.map(async sku => {
    const query = new URLSearchParams({search: sku, page_size: "12"});
    const page = await publicApi<PageResult<Medicine>>(`medicines/?${query}`).catch(() => null);
    return page?.results.find(row => row.sku === sku && row.id !== medicine.id &&
      (!medicine.family_code || row.family_code !== medicine.family_code) && row.dispensing_status === "non_prescription");
  }));
  const cards = groupMedicineFamilies(matched.filter((row): row is Medicine => !!row));
  if (!cards.length) return null;
  return <section className={styles.related} aria-labelledby="related-products">
    <h2 id="related-products">{textFor(locale, "relatedMedicines")}</h2>
    <MedicineGrid>{cards.map(({ code, medicine: other }) =>
      <MedicineCard key={code} medicine={other} />)}</MedicineGrid>
  </section>;
}
