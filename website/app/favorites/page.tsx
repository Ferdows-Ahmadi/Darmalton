"use client";
import { useEffect, useState } from "react";
import { MedicineCard } from "@/components/MedicineCard";
import { MedicineGrid } from "@/components/MedicineGrid";
import { useLocale } from "@/components/LocaleProvider";
import { Loading, State } from "@/components/StoreUI";
import { apiFetch } from "@/lib/api";
import { useFavorites } from "@/components/FavoritesProvider";
import { useAuthenticated } from "@/components/AuthStateProvider";
import Link from "next/link";
import { CareIcon } from "@/components/design/CareIcon";
import styles from "@/components/DirectoryPage.module.css";
import type { Medicine, PageResult } from "@/lib/types";

export default function FavoritesPage() {
  const { t } = useLocale();
  const {ids} = useFavorites();
  const authenticated = useAuthenticated();
  const [data, setData] = useState<{ ids: string[]; rows: Medicine[] } | null>(null);
  const [failed, setFailed] = useState(false);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    if (!ids?.length) return;
    const savedIds = ids;
    const controller = new AbortController();
    setFailed(false);
    async function load() {
      const rows: Medicine[] = [];
      for (let start = 0; start < savedIds.length; start += 60) {
        const query = new URLSearchParams({
          ids: savedIds.slice(start, start + 60).join(","), page_size: "60",
          family_listing: "false", include_variants: "false"
        });
        const page = await apiFetch<PageResult<Medicine>>(`medicines/?${query}`, { signal: controller.signal });
        rows.push(...page.results);
      }
      if (!controller.signal.aborted) setData({ ids: savedIds, rows });
    }
    load().catch(() => { if (!controller.signal.aborted) setFailed(true); });
    return () => controller.abort();
  }, [ids, attempt]);
  // A customer may save several distinct packs from the same family.
  const rows = data && data.ids === ids ? data.rows.filter(row => ids.includes(row.id)) : null;
  return <section className={styles.directory}>
    <h1>{t("favorites")}</h1>
    <p className={styles.caption}>{t(authenticated ? "syncedFavorites" : "deviceFavorites")}</p>
    {ids === null ? <Loading /> : !ids.length || rows?.length === 0 ?
      <div className={styles.empty} role="status">
        <CareIcon name="heart" size={54}/>
        <p>{t("emptyFavorites")}</p>
        <Link href="/shop">{t("shop")}</Link>
      </div> :
      failed ? <State kind="error" title="unavailable" body="connection" retry={() => setAttempt(value => value + 1)} /> :
      !rows ? <Loading /> : <MedicineGrid>{rows.map(medicine =>
        <MedicineCard key={medicine.id} medicine={medicine} presentation="marketplace" />)}</MedicineGrid>}
  </section>;
}
