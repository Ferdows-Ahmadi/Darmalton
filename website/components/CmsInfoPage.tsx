import { CmsImage } from "./CmsImage";
import { InfoPage } from "./InfoPage";
import type { Locale } from "@/lib/locale";
import type { PublicContentPage } from "@/lib/types";
import { cmsText } from "@/lib/cms-locale";

export function CmsInfoPage({
  page,
  eyebrow,
  locale,
  phone,
  utility = false,
  className
}: {
  page: PublicContentPage;
  eyebrow: string;
  locale: Locale;
  phone?: string;
  utility?: boolean;
  className?: string;
}) {
  const summary = cmsText(page.summary, page.summary_dari, locale, page.summary_pashto);
  const body = cmsText(page.body, page.body_dari, locale, page.body_pashto);
  return (
    <InfoPage
      utility={utility}
      className={className}
      eyebrow={eyebrow}
      title={cmsText(page.title, page.title_dari, locale, page.title_pashto)}
      intro={summary === body ? "" : summary}
    >
      {page.image_url && (
        <div className="cms-info-image">
          <CmsImage
            src={page.image_url}
            alt={cmsText(page.alt_text, page.alt_text_dari, locale, page.alt_text_pashto) || cmsText(page.title, page.title_dari, locale, page.title_pashto)}
          />
        </div>
      )}
      <div className="cms-rich-text" dir="auto">{body}</div>
      {phone && <a className="button secondary" href={`tel:${phone}`} dir="ltr">{phone}</a>}
    </InfoPage>
  );
}
