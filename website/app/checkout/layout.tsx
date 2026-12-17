import { PublicAnnouncements } from "@/components/PublicAnnouncements";
import { publicCmsList } from "@/lib/public-cms";
import { serverLocale } from "@/lib/server-locale";
import type { PublicAnnouncement } from "@/lib/types";

export default async function CheckoutLayout({ children }: { children: React.ReactNode }) {
  const [locale, announcements] = await Promise.all([
    serverLocale(),
    publicCmsList<PublicAnnouncement>("cms/announcements/?placement=CHECKOUT&ordering=display_order"),
  ]);
  return (
    <>
      <PublicAnnouncements locale={locale} announcements={announcements} />
      {children}
    </>
  );
}
