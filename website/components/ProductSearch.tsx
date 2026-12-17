"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { useLocale } from "./LocaleProvider";
import { CareIcon } from "./design/CareIcon";
import { formatMoney, localizeDigits, productName } from "@/lib/locale";
import { apiFetch } from "@/lib/api";
import type { Medicine, PageResult } from "@/lib/types";
import {
  groupMedicineFamilies,
  stockLabel,
  dosageFormName,
  retailPack,
} from "@/lib/storefront";
import { packIllustration } from "@/lib/pack-illustration";
import { MedicineMedia } from "./MedicineMedia";

export function ProductSearch() {
  const { locale, t } = useLocale();
  const router = useRouter();
  const path = usePathname();
  const [query, setQuery] = useState("");
  const [suggestions, setSuggestions] = useState<{
    query: string;
    results: Medicine[];
  }>({ query: "", results: [] });
  const [active, setActive] = useState(-1);
  const [open, setOpen] = useState(false);
  useEffect(() => {
    const term = query.trim();
    if (term.length < 2) return;
    const controller = new AbortController();
    const timer = setTimeout(async () => {
      try {
        const page = await apiFetch<PageResult<Medicine>>(
          `medicines/?family_listing=true&include_variants=false&page_size=6&search=${encodeURIComponent(term)}`,
          { signal: controller.signal },
        );
        if (!controller.signal.aborted)
          setSuggestions({ query: term, results: page.results.slice(0, 6) });
      } catch {
        if (!controller.signal.aborted)
          setSuggestions({ query: term, results: [] });
      }
    }, 150);
    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  }, [query]);
  const families = groupMedicineFamilies(
    query.trim().length >= 2 && suggestions.query === query.trim()
      ? suggestions.results
      : [],
  );
  useEffect(() => {
    setOpen(false);
  }, [path]);
  return (
    <form
      className="header-search"
      role="search"
      action="/shop"
      onSubmit={(e) => {
        if (open && active >= 0 && families[active]) {
          e.preventDefault();
          router.push(`/medicines/${families[active].medicine.id}`);
        }
        setOpen(false);
      }}
    >
      <input
        aria-label={t("searchButton")}
        name="search"
        maxLength={160}
        value={query}
        onFocus={() => setOpen(true)}
        onBlur={() => setTimeout(() => setOpen(false), 160)}
        onChange={(e) => {
          setQuery(e.target.value);
          setActive(-1);
          setOpen(true);
        }}
        placeholder={t("search")}
        role="combobox"
        aria-expanded={open && families.length > 0}
        aria-controls="search-results"
        aria-autocomplete="list"
        aria-activedescendant={
          open && active >= 0 && families[active]
            ? `search-option-${active}`
            : undefined
        }
        autoComplete="off"
        onKeyDown={(e) => {
          if (e.key === "Escape") setOpen(false);
          if (e.key === "ArrowDown") {
            e.preventDefault();
            setActive((v) => Math.min(v + 1, families.length - 1));
            setOpen(true);
          }
          if (e.key === "ArrowUp") {
            e.preventDefault();
            setActive((v) => Math.max(v - 1, 0));
          }
        }}
      />
      <button aria-label={t("searchButton")}>
        <CareIcon name="search" size={20} />
      </button>
      {open && families.length > 0 && (
        <div
          className="search-results"
          id="search-results"
          role="listbox"
          aria-label={t("products")}
        >
          {families.map((family, i) => {
            const medicine = family.medicine;
            const selected = retailPack(medicine, locale);
            const pack = [
              selected.strength,
              selected.pack,
              !medicine.retail && dosageFormName(medicine, locale),
            ]
              .filter(Boolean)
              .join(" · ");
            return (
              <Link
                id={`search-option-${i}`}
                role="option"
                aria-selected={i === active}
                className={`search-result${i === active ? " selected" : ""}`}
                href={`/medicines/${medicine.id}`}
                key={family.code}
              >
                <span className="search-result-image">
                  <MedicineMedia
                    imageUrl={selected.image}
                    illustration={packIllustration(medicine, selected.image)}
                    form={medicine.dosage_form?.name}
                    alt=""
                    fill
                    sizes="58px"
                  />
                </span>
                <span className="search-result-copy">
                  <strong>{productName(medicine, locale)}</strong>
                  <small>
                    <bdi>{localizeDigits(pack, locale)}</bdi>
                  </small>
                  <em>
                    <bdi>
                      {medicine.price && Number(medicine.price) > 0
                        ? formatMoney(medicine.price, locale) + " · "
                        : ""}
                    </bdi>
                    {t(stockLabel(medicine))}
                  </em>
                </span>
              </Link>
            );
          })}
        </div>
      )}
    </form>
  );
}
