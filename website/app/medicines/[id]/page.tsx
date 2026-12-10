import { notFound } from "next/navigation";
import { Suspense } from "react";
import { ProductDetail } from "@/components/ProductDetail";
import { RelatedMedicines } from "@/components/RelatedMedicines";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Medicine, PageResult } from "@/lib/types";

export default async function MedicinePage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const locale = await serverLocale();
  let medicine: Medicine;
  try {
    medicine = await publicApi<Medicine>(`medicines/${id}/?include_variants=true`);
  } catch {
    notFound();
  }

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
    const family = await publicApi<PageResult<Medicine>>(`medicines/?${query}`);
    const members = family.results[0]?.family_variants;
    if (!members?.some(member => member.id === medicine.id)) {
      throw new Error("Could not load the medicine family.");
    }
    variants = members;
  }
  return <ProductDetail key={selected.id} locale={locale} medicine={selected} variants={variants}
    related={<Suspense fallback={null}><RelatedMedicines medicine={selected} locale={locale} /></Suspense>} />;
}
