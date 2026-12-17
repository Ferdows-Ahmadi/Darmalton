import { cmsText } from "@/lib/cms-locale";
import type { Locale } from "@/lib/locale";
import type { PublicAnnouncement } from "@/lib/types";
import { CmsActionLink } from "./CmsActionLink";
import styles from "./HealthContent.module.css";

export function PublicAnnouncements({
  announcements,
  locale = "fa-AF"
}: {
  announcements: PublicAnnouncement[];
  locale?: Locale;
}) {
  if (announcements.length === 0) return null;
  return (
    <section className={`public-announcements ${styles.notices}`} aria-label={locale === "en" ? "Pharmacy announcements" : locale === "ps-AF" ? "د درملتون خبرتیاوې" : "اطلاعیه‌های درملتون"}>
      {announcements.map((announcement) => (
        <article
          className={`public-announcement announcement-${announcement.level.toLowerCase()}`}
          key={announcement.id}
        >
          <div>
            <strong dir="auto">{cmsText(announcement.title, announcement.title_dari, locale, announcement.title_pashto)}</strong>
            <p dir="auto">{cmsText(announcement.body, announcement.body_dari, locale, announcement.body_pashto)}</p>
          </div>
          {announcement.action_url &&
            (cmsText(announcement.action_label, announcement.action_label_dari, locale, announcement.action_label_pashto)) && (
              <CmsActionLink
                className="announcement-action"
                href={announcement.action_url}
                label={cmsText(announcement.action_label, announcement.action_label_dari, locale, announcement.action_label_pashto)}
              />
            )}
        </article>
      ))}
    </section>
  );
}
