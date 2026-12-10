import { Catalogue } from "@/components/Catalogue";
import { PageTitle, State } from "@/components/StoreUI";
import { catalogueApiQuery } from "@/lib/catalogue-context";
import { publicApi } from "@/lib/server-api";
import type { Category, Medicine, PageResult } from "@/lib/types";
export default async function ShopPage({ searchParams }: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const query = new URLSearchParams();
  for (const [key, value] of Object.entries(await searchParams)) {
    if (typeof value === "string") query.set(key, value);
  }
  const data = await Promise.all([
    publicApi<Category[]>("categories/"),
    publicApi<PageResult<Medicine>>(`medicines/?${catalogueApiQuery(query)}`)
  ]).catch(() => null);
  return <><PageTitle title="shop"/><section className="page-section">{data
    ? <Catalogue presentation="marketplace" categories={data[0]} medicines={data[1]}/>
    : <State kind="error" title="unavailable" body="connection"/>}</section></>;
}
