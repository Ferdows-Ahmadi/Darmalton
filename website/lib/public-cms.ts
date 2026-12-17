import { publicApi } from "./server-api";
import type {
  Medicine,
  PageResult,
  PublicAnnouncement,
  PublicBanner,
  PublicContentPage,
  PublicFeaturedMedicine,
} from "./types";

export async function publicCmsList<T>(path: string): Promise<T[]> {
  try {
    return (await publicApi<PageResult<T>>(path)).results;
  } catch {
    return [];
  }
}

export async function publicContentPage(slug: string) {
  const pages = await publicCmsList<PublicContentPage>(`cms/pages/?slug=${encodeURIComponent(slug)}`);
  return pages[0] ?? null;
}

export async function publicFeatures(
  placement: "HOME_FEATURED" | "HOME_RECOMMENDED" | "CATALOGUE_FEATURED",
) {
  const rows = await publicCmsList<PublicFeaturedMedicine>(
    "cms/featured-medicines/?ordering=display_order&page_size=6&placement=" + placement,
  );
  // Keep the selected pack. A family representative can differ in strength, price or Rx rules.
  const seen = new Set<string>();
  const selected = rows.filter((feature) => {
    const key = feature.family_code || feature.medicine_id;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
  const items = await Promise.all(
    selected.slice(0, 6).map(async (feature) => {
      try {
        const medicine = await publicApi<Medicine>("medicines/" + feature.medicine_id + "/");
        return { feature, medicine };
      } catch {
        return null;
      }
    }),
  );
  return items.filter((item) => item !== null);
}

export function publicBanners(placement: "HOME_HERO" | "HOME_SECONDARY" | "CATALOGUE") {
  return publicCmsList<PublicBanner>(
    "cms/banners/?channel=web&ordering=display_order&placement=" + placement,
  );
}

export async function publicHomeCms() {
  const [heroes, secondary, announcements, featuredMedicines, recommended, articles] = await Promise.all(
    [
      publicBanners("HOME_HERO"),
      publicBanners("HOME_SECONDARY"),
      publicCmsList<PublicAnnouncement>("cms/announcements/?placement=HOME&ordering=display_order"),
      publicFeatures("HOME_FEATURED"),
      publicFeatures("HOME_RECOMMENDED"),
      publicCmsList<PublicContentPage>("cms/health-articles/?ordering=display_order"),
    ],
  );
  return {
    heroes,
    secondary,
    announcements,
    featuredMedicines,
    recommended,
    articles: articles.slice(0, 3),
  };
}
