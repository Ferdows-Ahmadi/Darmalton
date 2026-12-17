import type { MetadataRoute } from "next";
import { publicRoutes, medicineId, languages } from "@/lib/page-policy";
import { localizedUrls, publicProduct } from "@/lib/seo";
import { publicApi } from "@/lib/server-api";
import type { Medicine, PageResult } from "@/lib/types";

export const dynamic = "force-dynamic";

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const paths = new Set(publicRoutes);
  // Bound API work and never follow a server-supplied pagination URL.
  for (let page = 1; page <= 10; page++) {
    const packs = await publicApi<PageResult<Medicine>>(
      `medicines/?page_size=100&page=${page}&ordering=name&include_variants=false`
    ).catch(() => null);
    if (!packs) break;
    for (const pack of packs.results) {
      if (medicineId.test(pack.id) && publicProduct(pack, "fa-AF")) paths.add("/medicines/" + pack.id);
    }
    if (!packs.next) break;
  }
  return Array.from(paths).flatMap(path => {
    const urls = localizedUrls(path);
    return languages.map(locale => ({ url: urls[locale], alternates: { languages: urls } }));
  });
}
