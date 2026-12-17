import Link from "next/link";
import { AppPromotion } from "@/components/home/AppPromotion";
import { serverLocale } from "@/lib/server-locale";
import { publicMetadata } from "@/lib/seo";
import { textFor } from "@/lib/locale";

export async function generateMetadata() {
  const lang = await serverLocale();
  return publicMetadata(
    "/app",
    lang,
    lang === "en"
      ? "Mobile app"
      : lang === "ps-AF"
        ? "د درملتون اپ"
        : "اپلیکیشن درملتون",
  );
}
export default async function AppPage() {
  const locale = await serverLocale();
  return (
    <div className="ps-width ps-mobile-page">
      <AppPromotion locale={locale} standalone />
      <Link className="ps-button" href="/shop">
        {textFor(locale, "backToShop")}
      </Link>
    </div>
  );
}
