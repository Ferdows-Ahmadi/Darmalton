import { publicMetadata } from "@/lib/seo";
import { serverLocale } from "@/lib/server-locale";
import { textFor } from "@/lib/locale";
import { StaticInfoPage } from "@/components/StaticInfoPage";
import { staticPages } from "@/lib/static-pages";

export async function generateMetadata() {
  const locale = await serverLocale();
  return publicMetadata("/help", locale, textFor(locale, "help"));
}

export default function HelpPage() {
  return <StaticInfoPage {...staticPages.help} variant="help" />;
}
