import type { Locale } from "./locale";

export function cmsText(english: string, dari: string, locale: Locale, pashto?: string) {
  if (locale === "ps-AF" && pashto) return pashto;
  return locale === "fa-AF" ? dari || english : english || dari;
}
