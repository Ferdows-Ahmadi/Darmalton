import type { Metadata } from "next";
import type { Locale } from "./locale";
import type { Medicine } from "./types";

export function siteOrigin(value = process.env.DARMALTON_SITE_ORIGIN || "https://darmalton.com") {
  const url = new URL(value);
  if (url.protocol !== "https:" && !["localhost", "127.0.0.1", "[::1]"].includes(url.hostname)) {
    throw new Error("Set DARMALTON_SITE_ORIGIN to the HTTPS website origin.");
  }
  if (url.protocol !== "http:" && url.protocol !== "https:") throw new Error("Invalid site origin.");
  return url.origin;
}

export function localizedUrls(path: string) {
  const url = new URL(path, siteOrigin());
  if (url.origin !== siteOrigin() || url.search || url.hash) throw new Error("Expected a public path.");
  return { "fa-AF": url.href + "?lang=fa-AF", "ps-AF": url.href + "?lang=ps-AF", en: url.href + "?lang=en", "x-default": url.href };
}

export function publicMetadata(path: string, locale: Locale, title: string): Metadata {
  const languages = localizedUrls(path);
  const canonical = languages[locale];
  return {
    title,
    alternates: { canonical, languages },
    openGraph: {
      type: "website", url: canonical, title, siteName: "Darmalton",
      locale: locale === "en" ? "en_US" : locale.replace("-", "_"),
      images: [siteOrigin() + "/brand/darmalton-logo.png"]
    },
    twitter: { card: "summary", title, images: [siteOrigin() + "/brand/darmalton-logo.png"] }
  };
}

// Public catalogue fields only. No medical claims, price, stock or provisional pack photos.
export function publicProduct(pack: Medicine, locale: Locale) {
  if (!pack.sku || /^(DEMO|REVIEW|TEST)-/i.test(pack.sku) ||
      !pack.brand_name || !pack.manufacturer?.name || !pack.dosage_form?.name || !pack.strength || !pack.pack_size ||
      !["prescription", "non_prescription"].includes(pack.dispensing_status ?? "") ||
      (pack.dispensing_status === "prescription") !== pack.prescription_required) {
    return null;
  }
  const brand = locale === "en" ? pack.brand_name :
    (locale === "ps-AF" && pack.brand_name_pashto) || pack.brand_name_dari || pack.brand_name;
  return {
    "@context": "https://schema.org",
    "@type": "Product",
    name: [brand, pack.strength, pack.dosage_form.name, pack.pack_size].join(" · "),
    url: localizedUrls("/medicines/" + pack.id)[locale],
    sku: pack.sku,
    manufacturer: { "@type": "Organization", name: pack.manufacturer.name }
  };
}

export function safeJsonLd(value: unknown) {
  return JSON.stringify(value).replace(/</g, "\\u003c");
}
