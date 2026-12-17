import { headers } from "next/headers";
import { cache } from "react";
import { medicineId } from "@/lib/page-policy";
import { publicMetadata, publicProduct, safeJsonLd } from "@/lib/seo";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import { ProductDetail } from "@/components/ProductDetail";
import { CatalogueRetry } from "@/components/CatalogueRetry";
import { RelatedMedicines } from "@/components/RelatedMedicines";
import { publicApi, PublicApiError } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Medicine, PageResult } from "@/lib/types";

type Props = { params: Promise<{ id: string }> };

function temporaryFailure(error: unknown) {
  if (error instanceof PublicApiError && (error.status === 429 || error.status >= 500)) {
    return { retryAfter: error.retryAfter || 0 };
  }
  throw error;
}

const getPack = cache(async (id: string) => {
  if (!medicineId.test(id)) notFound();
  try {
    const pack = await publicApi<Medicine>(`medicines/${id}/?include_variants=true`);
    if (!pack || pack.id !== id.toLowerCase()) throw new PublicApiError(502);
    return { pack };
  } catch (error) {
    if (error instanceof PublicApiError && error.status === 404) notFound();
    return temporaryFailure(error);
  }
});

export async function generateMetadata({ params }: Props) {
  const { id } = await params;
  const locale = await serverLocale();
  const result = await getPack(id);
  const product = "pack" in result && publicProduct(result.pack, locale);
  return product ? publicMetadata("/medicines/" + id, locale, product.name)
    : { robots: { index: false, follow: false } };
}

export default async function MedicinePage({ params }: Props) {
  const { id } = await params;
  const locale = await serverLocale();
  const result = await getPack(id);
  if ("retryAfter" in result) return <CatalogueRetry retryAfter={result.retryAfter} />;
  const medicine = result.pack;
  const product = publicProduct(medicine, locale);
  const nonce = (await headers()).get("x-nonce") ?? undefined;

  const { family_variants: supplied, ...selected } = medicine;
  let variants = supplied ?? [selected];
  if (supplied === undefined && selected.family_code) {
    // Pagination here applies to families. The one matching row includes every active SKU.
    const query = new URLSearchParams({
      family_code: medicine.family_code,
      family_listing: "true",
      include_variants: "true",
      page_size: "1"
    });
    const family = await publicApi<PageResult<Medicine>>(`medicines/?${query}`).catch(temporaryFailure);
    if ("retryAfter" in family) return <CatalogueRetry retryAfter={family.retryAfter} />;
    const members = family.results[0]?.family_variants;
    if (!members?.some(member => member.id === medicine.id)) {
      return <CatalogueRetry />;
    }
    variants = members;
  }
  return <>
    {product && <script type="application/ld+json" nonce={nonce} dangerouslySetInnerHTML={{ __html: safeJsonLd(product) }} />}
    <ProductDetail key={selected.id} locale={locale} medicine={selected} variants={variants}
    related={<Suspense fallback={null}><RelatedMedicines medicine={selected} locale={locale} /></Suspense>} />
  </>;
}
