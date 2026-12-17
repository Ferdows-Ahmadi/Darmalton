"use client";
// Adapted from Persian Shop's ProductsPage and ProductFiltersPanel.
// Sorting, filtering and pagination always use Django's result set.
import { useState, type FormEvent } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import Link from "next/link";
import { MedicineGrid } from "./MedicineGrid";
import { MedicineCard } from "./MedicineCard";
import { useLocale } from "./LocaleProvider";
import { productResultCount } from "@/lib/locale";
import { categoryName, groupMedicineFamilies, shopperCategories, shopperCategoryLabel } from "@/lib/storefront";
import { cataloguePath, catalogueUrl, type CatalogueContext } from "@/lib/catalogue-context";
import { words } from "@/lib/design-copy";
import { State } from "./StoreUI";
import { CareIcon } from "./design/CareIcon";
import type { Category, Medicine, PageResult } from "@/lib/types";
import styles from "../app/shop/shop.module.css";

export function Catalogue({ categories, medicines, presentation, context }: {
  categories: Category[];
  medicines: PageResult<Medicine>;
  presentation?: "marketplace";
  context?: CatalogueContext;
}) {
  const { locale, t } = useLocale();
  const params = useSearchParams();
  const router = useRouter();
  const [mobileFiltersOpen, setMobileFiltersOpen] = useState(false);
  const path = cataloguePath(context);
  const category = context?.kind === "category" || (!context && !!(params.get("category") || params.get("shopper_category")) && !params.get("search") && !params.get("offers") && !params.get("manufacturer"));
  const families = groupMedicineFamilies(medicines.results);
  const selected = context?.kind === "category" ? context.value : params.get("category");
  const shopperCategory = shopperCategories.find(item => item.slug === params.get("shopper_category"));
  const selectedName = categories.find(item => item.slug === selected);
  const title = context?.label || (shopperCategory ? shopperCategoryLabel(shopperCategory, locale)
    : selectedName ? categoryName(selectedName, locale) : params.get("offers") === "true" ? t("specialOffers") : t("shop"));
  const currentPage = Math.max(1, Number(params.get("page")) || 1);
  function url(key: string, value: string) {
    return catalogueUrl(params, key, value, context);
  }
  function search(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const value = String(new FormData(event.currentTarget).get("search") || "").trim();
    router.push(url("search", value));
  }
  function apply(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const next = new URLSearchParams();
    new FormData(event.currentTarget).forEach((value, key) => {
      if (value) next.set(key, String(value));
    });
    setMobileFiltersOpen(false);
    router.push(path + (next.size ? "?" + next : ""));
  }
  return <>
    <form className={styles.search} role="search" aria-label={title} onSubmit={search}>
      <input key={params.get("search")} name="search" type="search" placeholder={t("search")}
        aria-label={t("searchButton")} defaultValue={params.get("search") || ""} maxLength={160}/>
      <button aria-label={t("searchButton")}><CareIcon name="search" size={19}/></button>
    </form>
    <div className={styles.toolbar}>
      <div><h1><bdi>{title}</bdi></h1>
        <p role="status">{productResultCount(medicines.count, locale)}</p>
      </div>
      <div className={styles.controls}>
        <button type="button" className={styles.mobileFilters} aria-expanded={mobileFiltersOpen}
          aria-controls="catalogue-filters" onClick={() => setMobileFiltersOpen(v => !v)}>
          <svg width="17" height="17" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.7" fill="none" aria-hidden="true">
            <path d="M3 7h4m5 0h9M3 17h9m5 0h4"/><circle cx="9.5" cy="7" r="2.5"/><circle cx="14.5" cy="17" r="2.5"/>
          </svg>
          {t("filters")}
        </button>
        <label><span>{t("sort")}</span>
          <select aria-label={t("sort")} value={params.get("ordering") || "name"} onChange={event => router.push(url("ordering", event.target.value))}>
            <option value="name">{t("name")}</option>
            <option value="price">{t("priceLow")}</option>
            <option value="-price">{t("priceHigh")}</option>
          </select>
        </label>
      </div>
    </div>
    <div className={styles.layout}>
      <aside id="catalogue-filters" className={styles.filters} data-open={mobileFiltersOpen} aria-label={t("filters")}>
        <div className={styles.filterTitle}><strong>{t("filters")}</strong>
          <button type="button" onClick={() => setMobileFiltersOpen(false)} aria-label={t("close")}>×</button>
        </div>
        <form key={path + params.toString()} action={path} onSubmit={apply}>
          {["search","shopper_category","manufacturer","prescription_required","ordering","retail_image","curated"].map(key =>
            params.get(key) && key !== context?.kind && <input key={key} type="hidden" name={key} value={params.get(key)!}/>)}
          {context?.kind !== "category" && categories.length > 0 && <fieldset>
            <legend>{t("categories")}</legend>
            <div className={styles.categories}>
              <label><input type="radio" name="category" value="" defaultChecked={!selected}/>{t("allCategories")}</label>
              {categories.map(item => <label key={item.id}>
                <input type="radio" name="category" value={item.slug} defaultChecked={selected === item.slug}/>
                <bdi>{categoryName(item,locale)}</bdi>
              </label>)}
            </div>
          </fieldset>}
          <fieldset>
            <legend>{t("price")} ({t("afn")})</legend>
            <div className={styles.range}>
              {(["min_price", "max_price"] as const).map((key, i) => <label key={key}>
                {t(i ? "maximum" : "minimum")}
                <input type="number" name={key} min="0" step="0.01" inputMode="decimal" defaultValue={params.get(key) || ""}/>
              </label>)}
            </div>
          </fieldset>
          <div className={styles.checks}>
            <label><input type="checkbox" name="in_stock" value="true" defaultChecked={params.get("in_stock")==="true"}/>{t("inStock")}</label>
            <label><input type="checkbox" name="offers" value="true" defaultChecked={params.get("offers")==="true"}/>{t("specialOffers")}</label>
          </div>
          <button type="submit" className={styles.apply}>{words(locale, "Apply filters", "اعمال فیلترها", "چاڼونه پلي کړئ")}</button>
          <Link href={path} onClick={() => setMobileFiltersOpen(false)}>{t("clear")}</Link>
        </form>
      </aside>
      <div className={styles.results}>
        {families.length ? <MedicineGrid category={category}>
          {families.map((family,index) => <MedicineCard categoryRow={category} priority={index < 2}
            key={family.code} medicine={family.medicine} presentation={presentation}/>)}
        </MedicineGrid> : <State title="noResults" body="trySearch" actionHref={path} actionLabel="clear"/>}
        {(medicines.previous || medicines.next) && <nav className={styles.pagination} aria-label={title}>
          {medicines.previous && <Link rel="prev" href={url("page",String(currentPage - 1))}>{t("previous")}</Link>}
          {medicines.next && <Link rel="next" href={url("page",String(currentPage + 1))}>{t("next")}</Link>}
        </nav>}
      </div>
    </div>
  </>;
}
