import { CmsInfoPage } from "@/components/CmsInfoPage";
import { StaticInfoPage } from "@/components/StaticInfoPage";
import { publicContentPage } from "@/lib/public-cms";
import { serverLocale } from "@/lib/server-locale";
import { staticPages } from "@/lib/static-pages";

export default async function DeliveryPolicyPage() {
  const [locale, page] = await Promise.all([serverLocale(), publicContentPage("delivery-policy")]);
  if (page) return <CmsInfoPage utility page={page} eyebrow={staticPages.delivery.eyebrow[locale]} locale={locale} />;
  return <StaticInfoPage {...staticPages.delivery} />;
}
