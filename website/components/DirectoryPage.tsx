"use client";
import { useState } from "react";
import Image from "next/image";
import Link from "next/link";
import { productResultCount, textFor, type Locale } from "@/lib/locale";
import { manufacturerName, categoryName, shopperCategories, shopperCategoryLabel } from "@/lib/storefront";
import type { Category, Manufacturer } from "@/lib/types";
import { State } from "./StoreUI";
import { artFor, healthShortcut, words } from "@/lib/design-copy";
import { CareIcon } from "./design/CareIcon";
import styles from "./DirectoryPage.module.css";

type Header = { locale: Locale; title: string };
function DirectoryHeader({ title, locale }: Header) {
  return <header>
    <nav aria-label={title}>
      <Link href="/">{textFor(locale, "home")}</Link><span aria-hidden="true"> / </span>
      <span aria-current="page">{title}</span>
    </nav>
    <h1>{title}</h1>
  </header>;
}

function DirectorySearch({ locale, title, query, onChange }: Header & {
  query: string; onChange: (value: string) => void;
}) {
  return <label className={styles.search}>
    <CareIcon name="search" size={18}/>
    <input type="search" value={query} onChange={event => onChange(event.target.value)}
      aria-label={textFor(locale,"searchButton") + " · " + title} placeholder={textFor(locale,"searchButton") + "…"} />
  </label>;
}

function matches(query: string, ...values: (string | undefined)[]) {
  return values.some(value => value?.toLowerCase().includes(query.trim().toLowerCase()));
}

function section(slug: string) {
  const art = artFor(slug);
  return art === "vitamins" || art === "medicine" ? art : "care";
}

export function CategoryDirectory({ categories, departments = [], locale, title }: Header & {
  categories: Category[];
  departments?: readonly (typeof shopperCategories)[number][];
}) {
  const [filter, setFilter] = useState("all");
  const [query, setQuery] = useState("");
  const sections = [
    ["all", words(locale,"All","همه","ټول")],
    ["medicine", words(locale,"Medicines","دواها","درمل")],
    ["vitamins", words(locale,"Supplements","مکمل‌ها","بشپړوونکي")],
    ["care", words(locale,"Care","مراقبت صحی","پاملرنه")]
  ];
  const available = new Set<string>([...departments, ...categories].map(item => section(item.slug)));
  const visible = departments.filter(item => (filter === "all" || filter === section(item.slug)) && matches(query, ...item.labels));
  const healthNeeds = categories.flatMap(item => {
    const original = categoryName(item, locale);
    const label = healthShortcut(item.slug, locale, original);
    if ((filter !== "all" && filter !== section(item.slug)) ||
      !matches(query, label, item.name, item.name_dari, item.name_pashto)) return [];
    return [{ item, label, original }];
  });

  return <section className={styles.directory}>
    <DirectoryHeader title={title} locale={locale}/>
    <div className={styles.tools}>
      <nav className={styles.tabs} aria-label={title}>
        {sections.filter(([key]) => key === "all" || available.has(key)).map(([key,label]) =>
          <button type="button" key={key} onClick={() => setFilter(key)} aria-pressed={filter === key}>{label}</button>)}
      </nav>
      <DirectorySearch locale={locale} title={title} query={query} onChange={setQuery}/>
    </div>
    {visible.length > 0 && <>
      <h2>{textFor(locale, "shopperCategories")}</h2>
      <div className={styles.departments}>
        {visible.map(item => <Link href={`/shop?shopper_category=${encodeURIComponent(item.slug)}`} key={item.slug}>
          <Image src={`/redesign/category-${artFor(item.slug)}.webp`} alt="" width={86} height={86}/>
          <strong>{shopperCategoryLabel(item, locale)}</strong>
        </Link>)}
      </div>
    </>}
    {healthNeeds.length > 0 && <>
      <h2>{textFor(locale,"healthNeeds")}</h2>
      <div className={styles.entries}>
        {healthNeeds.map(({ item, label, original }) => <Link href={`/categories/${encodeURIComponent(item.slug)}`} key={item.id}>
          <Image src={`/redesign/category-${artFor(item.slug)}.webp`} alt="" width={54} height={54}/>
          <span><strong><bdi>{label}</bdi></strong>{label !== original && <small><bdi>{original}</bdi></small>}</span>
          <CareIcon name="right" size={16}/>
        </Link>)}
      </div>
    </>}
    {!visible.length && !healthNeeds.length && <State title="noResults" body="trySearch"/>}
  </section>;
}

function ManufacturerLogo({ item }: { item: Manufacturer }) {
  const [failed, setFailed] = useState(false);
  // A public logo is a guarded API resource. Keep requests on the same origin
  // and never pass an untrusted remote host to the Next image optimizer.
  const available = item.logo_url && /^[0-9a-f-]{36}$/i.test(item.id) && !failed;
  return <span className={styles.logo}>
    {available
      ? <Image src={`/api/backend/manufacturers/${item.id}/logo`} alt="" fill unoptimized
          onError={() => setFailed(true)}/>
      : <CareIcon name="orders" size={26}/>}
  </span>;
}

export function ManufacturerDirectory({ manufacturers, locale, title }: Header & { manufacturers: Manufacturer[] }) {
  const [query, setQuery] = useState("");
  const rows = manufacturers.filter(item => matches(query, item.name, item.name_dari, item.name_pashto));
  return <section className={styles.directory}>
    <DirectoryHeader title={title} locale={locale}/>
    <DirectorySearch locale={locale} title={title} query={query} onChange={setQuery}/>
    {rows.length ? <div className={styles.entries}>
      {rows.map(item => <Link href={`/manufacturers/${encodeURIComponent(item.name)}`} key={item.id}>
        <ManufacturerLogo item={item}/>
        <span><strong><bdi>{manufacturerName(item, locale)}</bdi></strong><small>{productResultCount(item.product_count,locale)}</small></span>
        <CareIcon name="right" size={16}/>
      </Link>)}
    </div> : <State title="noResults" body="trySearch"/>}
  </section>;
}
