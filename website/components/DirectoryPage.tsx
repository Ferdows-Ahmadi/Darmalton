"use client";
import { useState } from "react";
import Image from "next/image";
import Link from "next/link";

import { productResultCount, textFor, type Locale } from "@/lib/locale";
import {

  manufacturerName,
  categoryName,
  shopperCategories,
  shopperCategoryLabel
} from "@/lib/storefront";
import type { Category, Manufacturer } from "@/lib/types";
import { State } from "./StoreUI";

import { artFor, groupDescription, healthShortcut, words } from "@/lib/design-copy";
import { CareIcon } from "./design/CareIcon";
export function CategoryDirectory({
  categories, departments=[],
  locale,
  title,
  intro
}: {
  categories: Category[]; departments?: readonly (typeof shopperCategories)[number][];
  locale: Locale;
  title: string;
  intro: string;
}) {
  const [filter,setFilter]=useState("all");
  const belongs=(slug:string)=>{const art=artFor(slug);return filter==="all" || (filter==="vitamins"?art==="vitamins":filter==="medicine"?art==="medicine":!["medicine","vitamins"].includes(art));};
  const sections=[["all",words(locale,"All","همه","ټول")],["medicine",words(locale,"Medicines","دواها","درمل")],["vitamins",words(locale,"Supplements","مکمل‌ها","بشپړوونکي")],["care",words(locale,"Care","مراقبت صحی","پاملرنه")]];
  const allSlugs=[...departments.map(d=>d.slug),...categories.map(c=>c.slug)];
  const visible=departments.filter(c=>belongs(c.slug));
  const healthNeeds = categories.filter(c=>belongs(c.slug)).map(category => ({
    key: category.id, category, label: categoryName(category, locale),
    image: category.image_url, href: `/categories/${category.slug}`
  }));
  return <>
    <header className="page-heading page-heading-categories category-page-heading">
      <div className="wrap"><div className="crumb"><Link href="/">{textFor(locale, "home")}</Link><span aria-hidden="true"> / </span><span>{title}</span></div><p className="page-heading-eyebrow">Darmalton</p><h1>{title}</h1><p>{intro}</p></div>
    </header>
    <section className="page-section category-directory">
      <nav className="care-directory-tabs" aria-label={title}>{sections.filter(([k])=>k==="all"||allSlugs.some(s=>k==="vitamins"?artFor(s)==="vitamins":k==="medicine"?artFor(s)==="medicine":!["vitamins","medicine"].includes(artFor(s)))).map(([k,label])=><button type="button" key={k} onClick={()=>setFilter(k)} aria-pressed={filter===k}>{label}</button>)}</nav>

      {visible.length>0 && <div className="section-heading"><h2>{textFor(locale, "shopperCategories")}</h2></div>}
      <div className="shopper-category-grid">
        {visible.map(category => <Link
          className="category-tile shopper-category-tile"
          href={`/shop?shopper_category=${category.slug}`}
          key={category.slug}
        >
          <Image src={`/redesign/category-${artFor(category.slug)}.webp`} alt="" width={72} height={72}/>
          <div><strong>{shopperCategoryLabel(category, locale)}</strong><small>{groupDescription(category.slug,locale)}</small></div><CareIcon name="right" size={17}/>
        </Link>)}
      </div>
      {healthNeeds.length>0 && <div className="section-heading health-need-heading"><h2>{textFor(locale, "healthNeeds")}</h2></div>}
      {healthNeeds.length ? <div className="health-need-grid">
        {healthNeeds.map(need => <Link className="health-need-card" href={need.href} key={need.key}>
          <span className="health-need-image"><Image src={`/redesign/category-${artFor(need.category.slug)}.webp`} alt="" fill sizes="72px"/></span>
          <div><strong>{healthShortcut(need.category.slug,locale,need.label)}</strong><small>{healthShortcut(need.category.slug,locale,need.label)===need.label?groupDescription(need.category.slug,locale):need.label}</small></div>
          <CareIcon name="right" size={17}/>
        </Link>)}
      </div> : visible.length?null:<State title="noResults" body="trySearch"/>}
    </section>
  </>;
}

export function ManufacturerDirectory({
  manufacturers,
  locale,
  title,
  intro
}: {
  manufacturers: Manufacturer[];
  locale: Locale;
  title: string;
  intro: string;
}) {
  return <>
    <header className="page-heading page-heading-manufacturers"><div className="wrap"><div className="crumb"><Link href="/">{textFor(locale, "home")}</Link><span aria-hidden="true"> / </span><span>{title}</span></div><p className="page-heading-eyebrow">Darmalton</p><h1>{title}</h1><p>{intro}</p></div></header>
    <section className="page-section">
      {manufacturers.length ? <div className="manufacturer-grid">
        {manufacturers.map(manufacturer => <Link
          className="panel manufacturer-card"
          href={`/manufacturers/${encodeURIComponent(manufacturer.name)}`}
          key={manufacturer.id}
        >
          {manufacturer.logo_url
            ? <span className="manufacturer-logo"><Image className="media-logo" src={manufacturer.logo_url} alt="" fill sizes="52px"/></span>
            : <span className="manufacturer-mark" aria-hidden="true">{manufacturer.name.slice(0, 1).toUpperCase()}</span>}
          <span><strong><bdi>{manufacturerName(manufacturer, locale)}</bdi></strong><small>{productResultCount(manufacturer.product_count, locale)}</small></span>
        </Link>)}
      </div> : <State title="noResults" body="trySearch"/>}
    </section>
  </>;
}
