import { publicMetadata } from "@/lib/seo";
import { CmsInfoPage } from "@/components/CmsInfoPage";
import { StaticInfoPage } from "@/components/StaticInfoPage";
import { publicContentPage } from "@/lib/public-cms";
import { serverLocale } from "@/lib/server-locale";
import { publicApi } from "@/lib/server-api";
import { staticPages } from "@/lib/static-pages";

function supportPhone(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const configured = value.trim();
  // Pilot policy supplies E.164 landlines or mobiles. Earlier channels also
  // allowed local or formatted Afghan mobile numbers.
  if (/^\+[1-9][0-9]{7,14}$/.test(configured)) return configured;
  const mobile = configured.replace(/[() -]/g, "").replace(/^0(?:093)?7/, "+937");
  return /^\+937[0-9]{8}$/.test(mobile) ? mobile : undefined;
}

export async function generateMetadata() {
  const locale = await serverLocale();
  return publicMetadata("/contact", locale, locale === "en" ? "Contact Darmalton" : locale === "ps-AF" ? "له درملتون سره اړیکه" : "تماس با درملتون");
}

export default async function ContactPage() {
  const locale = await serverLocale();
  const [page, phone] = await Promise.all([
    publicContentPage("contact"),
    publicApi<{ phone?: unknown }>("support/channels/")
      .then(channel => supportPhone(channel.phone))
      .catch(() => undefined)
  ]);
  if (page)
    return (
      <CmsInfoPage
        utility
        page={page}
        phone={phone}
        eyebrow={staticPages.contact.eyebrow[locale]}
        locale={locale}
      />
    );
  return <StaticInfoPage {...staticPages.contact} phone={phone} />;
}
