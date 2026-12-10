import { MarketplaceHome } from "@/components/home/MarketplaceHome";
import { publicHomeCms } from "@/lib/public-cms";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Category, Manufacturer, Medicine, PageResult } from "@/lib/types";

import { stockedDepartments } from "@/lib/stocked-departments";
export default async function Home() {
  const [locale, cms, medicines, manufacturers, photographed, offers, departments, categories] = await Promise.all([
    serverLocale(),
    publicHomeCms(),
    publicApi<PageResult<Medicine>>("medicines/?family_listing=true&include_variants=false&ordering=name&page_size=24").catch(() => null),
    publicApi<Manufacturer[]>("manufacturers/").catch(() => []),
    publicApi<PageResult<Medicine>>("medicines/?retail_image=true&family_listing=true&include_variants=false&page_size=48").catch(() => null),
    publicApi<PageResult<Medicine>>("medicines/?offers=true&retail_image=true&family_listing=true&include_variants=false&page_size=12").catch(() => null), stockedDepartments(), publicApi<Category[]>("categories/").catch(()=>[])
  ]);
  return <MarketplaceHome locale={locale} departments={departments} categories={categories} cms={cms} medicines={medicines?.results ?? []}
    photographed={photographed?.results.filter(m => m.retail?.image_url) ?? []} offers={offers?.results ?? []}
    manufacturers={manufacturers} />;
}
