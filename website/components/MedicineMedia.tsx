"use client";

import Image, { type ImageProps } from "next/image";
import { useState } from "react";
import { useLocale } from "./LocaleProvider";

// Neutral dosage-form pictograms. They never depict an unverified branded pack.
const forms = {
  tablet: '<circle cx="48" cy="48" r="25"/><path d="m30 66 36-36"/>',
  capsule: '<g transform="rotate(42 48 48)"><rect x="33" y="17" width="30" height="62" rx="15"/><path d="M33 48h30"/></g>',
  bottle: '<rect x="35" y="20" width="26" height="9" rx="2"/><path d="M38 30v8l-9 10v23q0 6 6 6h26q6 0 6-6V48l-9-10v-8"/><path d="M30 51h36v15H30z"/>',
  medicine: '<rect x="21" y="21" width="54" height="54" rx="12"/><path d="M48 34v28M34 48h28"/>'
} as const;
function fallbackForm(value: string) {
  if (/capsul/i.test(value)) return "capsule";
  if (/tablet|caplet/i.test(value)) return "tablet";
  if (/suspension|syrup|liquid|solution|drops/i.test(value)) return "bottle";
  return "medicine";
}
const fallbackImages = Object.fromEntries(Object.entries(forms).map(([key, shape]) => [key,
  "data:image/svg+xml," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 120" width="320" height="240"><g transform="translate(32 12)" fill="none" stroke="#b97559" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round">${shape}</g></svg>`)
]));
type MedicineMediaProps = Omit<ImageProps, "src" | "alt" | "onError"> & {
  imageUrl: string;
  illustration?: string;
  alt: string;
  fallbackLabel?: string;
  form?: string;
};

export function MedicineMedia({
  imageUrl,
  illustration,
  alt,
  className,
  fallbackLabel,
  form = "",
  ...imageProps
}: MedicineMediaProps) {
  const { t } = useLocale();
  const [failedImage, setFailedImage] = useState<string | null>(null);
  const unavailable = !imageUrl || imageUrl === failedImage || imageUrl.endsWith("/medicine-fallback.svg");
  const kind = fallbackForm(form);
  const artwork = !imageUrl && illustration !== failedImage ? illustration : undefined;
  const source = artwork || (unavailable ? fallbackImages[kind] : imageUrl);
  const caption = artwork ? t("packIllustration") : fallbackLabel;

  return (
    <><Image
      {...imageProps}
      data-pack-illustration={artwork ? "true" : undefined}
      data-image-fallback={unavailable ? kind : undefined}
      className={["media-product", className].filter(Boolean).join(" ")}
      src={source}
      alt={artwork && alt ? [alt, caption].join(" — ") : alt}
      unoptimized={unavailable || source.endsWith(".svg")}
      onError={() => { if (artwork || !unavailable) setFailedImage(source); }}
    />{unavailable && fallbackLabel && <span className="pack-image-caption">{caption}</span>}</>
  );
}
