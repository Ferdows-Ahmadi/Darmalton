import { publicApi } from "./server-api";
import type {
  Medicine,
  PageResult,
  PublicAnnouncement,
  PublicBanner,
  PublicContentPage,
  PublicFeaturedMedicine
} from "./types";

export async function publicCmsList<T>(path: string): Promise<T[]> {
  try {
    return (await publicApi<PageResult<T>>(path)).results;
  } catch {
    return [];
  }
}

export async function publicContentPage(slug: string) {
  const pages = await publicCmsList<PublicContentPage>(
    `cms/pages/?slug=${encodeURIComponent(slug)}`
  );
  return pages[0] ?? null;
}

export async function publicHomeCms() {
  const [heroes, announcements, features, articles] = await Promise.all([
    publicCmsList<PublicBanner>(
      "cms/banners/?placement=HOME_HERO&ordering=display_order"
    ),
    publicCmsList<PublicAnnouncement>(
      "cms/announcements/?placement=HOME&ordering=display_order"
    ),
    publicCmsList<PublicFeaturedMedicine>(
      "cms/featured-medicines/?placement=HOME_FEATURED&ordering=display_order"
    ),
    publicCmsList<PublicContentPage>(
      "cms/health-articles/?ordering=display_order"
    )
  ]);
  const uniqueFeatures = new Map<string, PublicFeaturedMedicine>();
  for (const feature of features) {
    const key = feature.family_code || `id:${feature.medicine_id}`;
    if (!uniqueFeatures.has(key)) uniqueFeatures.set(key, feature);
  }
  const featuredMedicines = (
    await Promise.all(
      [...uniqueFeatures.values()].slice(0, 6).map(async (feature) => {
        try {
          if (!feature.family_code) {
            const medicine = await publicApi<Medicine>(`medicines/${feature.medicine_id}/`);
            return { feature, medicine };
          }
          const query = new URLSearchParams({
            family_code: feature.family_code,
            family_listing: "true",
            include_variants: "false"
          });
          const page = await publicApi<PageResult<Medicine>>(`medicines/?${query}`);
          return page.results[0] ? { feature, medicine: page.results[0] } : null;
        } catch {
          return null;
        }
      })
    )
  ).filter(
    (item): item is { feature: PublicFeaturedMedicine; medicine: Medicine } =>
      item !== null
  );
  return {
    heroes: heroes.slice(0, 3),
    announcements,
    featuredMedicines,
    articles: articles.slice(0, 3)
  };
}
