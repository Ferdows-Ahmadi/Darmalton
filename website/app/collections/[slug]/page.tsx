import { notFound } from "next/navigation";
import { Catalogue } from "@/components/Catalogue";
import { State } from "@/components/StoreUI";
import { catalogueApiQuery, type CatalogueContext } from "@/lib/catalogue-context";
import { marketplaceText } from "@/lib/marketplace-copy";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Category, Medicine, PageResult } from "@/lib/types";
import styles from "../../shop/shop.module.css";

const collections = {
  "daily-supplements": {
    title: "dailySupplements",
    description: { en: "Browse the pharmacy’s vitamin and supplement packs by strength and size.", "fa-AF": "ویتامین‌ها و مکمل‌های داروخانه را بر اساس مقدار و اندازهٔ بسته ببینید.", "ps-AF": "د درملتون ویټامینونه او بشپړوونکي د قوت او بستې د اندازې له مخې وګورئ." }
  },
  "everyday-care": {
    title: "dailyCare",
    description: { en: "Browse packs listed by the pharmacy for purchase without a prescription.", "fa-AF": "بسته‌هایی را ببینید که داروخانه برای خرید بدون نسخه فهرست کرده است.", "ps-AF": "هغه بستې وګورئ چې درملتون له نسخې پرته د پېرلو لپاره لېست کړې دي." }
  },
  "iron-supplements": {
    title: "ironSupplements",
    description: { en: "Compare the strengths, forms and pack sizes of iron supplements.", "fa-AF": "مقدار آهن، شکل دوا و اندازهٔ بسته‌های مکمل آهن را مقایسه کنید.", "ps-AF": "د اوسپنې د بشپړوونکو قوت، بڼه او د بستې اندازه پرتله کړئ." }
  }
} as const;

export default async function Collection({ params, searchParams }: {
  params: Promise<{ slug: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ slug }, filters, locale] = await Promise.all([params, searchParams, serverLocale()]);
  if (!Object.hasOwn(collections, slug)) notFound();
  const definition = collections[slug as keyof typeof collections];
  const title = marketplaceText(locale, definition.title);
  const context: CatalogueContext = { kind: "collection", value: slug, label: title };
  const query = new URLSearchParams();
  for (const [key, value] of Object.entries(filters)) if (typeof value === "string") query.set(key, value);
  const data = await Promise.all([publicApi<Category[]>("categories/"),
    publicApi<PageResult<Medicine>>(`medicines/?${catalogueApiQuery(query, context)}`)]).catch(() => null);
  return <div className={styles.shop}>
    <header className="page-heading"><div className="wrap"><h1>{title}</h1><p>{definition.description[locale]}</p></div></header>
    <section className="page-section">{data
      ? <Catalogue categories={data[0]} medicines={data[1]} context={context} presentation="marketplace" />
      : <State kind="error" title="unavailable" body="connection" />}</section>
  </div>;
}
