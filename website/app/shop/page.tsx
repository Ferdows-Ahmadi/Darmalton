import { publicMetadata } from "@/lib/seo";
import { serverLocale } from "@/lib/server-locale";
import { textFor } from "@/lib/locale";
import { Catalogue } from "@/components/Catalogue";
import { ProductGrid } from "@/components/home/MarketplaceHome";
import { HeroCarousel } from "@/components/HeroCarousel";
import { groupMedicineFamilies } from "@/lib/storefront";
import { publicBanners, publicFeatures } from "@/lib/public-cms";
import { CatalogueRetry } from "@/components/CatalogueRetry";
import { catalogueApiQuery } from "@/lib/catalogue-context";
import { publicApi, PublicApiError } from "@/lib/server-api";
import type { Category, Medicine, PageResult } from "@/lib/types";
export async function generateMetadata() {
  const locale = await serverLocale();
  return publicMetadata("/shop", locale, textFor(locale, "shop"));
}

export default async function ShopPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const query = new URLSearchParams();
  for (const [key, value] of Object.entries(await searchParams)) {
    if (typeof value === "string") query.set(key, value);
  }
  const data = await Promise.all([
    publicApi<Category[]>("categories/"),
    publicApi<PageResult<Medicine>>(`medicines/?${catalogueApiQuery(query)}`),
  ]).catch((error: unknown) => {
    if (error instanceof PublicApiError) return error;
    throw error;
  });
  if (data instanceof PublicApiError) return <CatalogueRetry retryAfter={data.retryAfter} />;
  const listing = <Catalogue presentation="marketplace" categories={data[0]} medicines={data[1]} />;
  if (query.size) return <section>{listing}</section>;
  const [locale, banners, rows] = await Promise.all([
    serverLocale(),
    publicBanners("CATALOGUE"),
    publicFeatures("CATALOGUE_FEATURED"),
  ]);
  const featured = groupMedicineFamilies(
    rows
      .map(({ medicine }) => medicine)
      .filter((m) => !m.prescription_required && m.dispensing_status === "non_prescription"),
  );
  return (
    <section>
      {(banners.length > 0 || featured.length > 0) && (
        <div className="ps-width ps-sections">
          {banners.length > 0 && (
            <div className="ps-campaigns">
              <HeroCarousel slides={banners} />
            </div>
          )}
          <ProductGrid
            locale={locale}
            href="/shop"
            families={featured}
            title={locale === "en" ? "Featured" : locale === "ps-AF" ? "ځانګړي" : "ویژه"}
          />
        </div>
      )}
      {listing}
    </section>
  );
}
