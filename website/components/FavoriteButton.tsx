"use client";
import { useState } from "react";
import { useFavorites } from "./FavoritesProvider";
import { useLocale } from "./LocaleProvider";
import styles from "./home/MarketplaceCard.module.css";

export function FavoriteButton({ id, name }: { id: string; name: string }) {
  const { t } = useLocale();
  const {ids,toggle} = useFavorites();
  const active = ids?.includes(id) ?? false;
  const [failed, setFailed] = useState(false);
  return <>
    <button className={styles.favorite} type="button" aria-pressed={active}
      aria-label={`${t(active ? "removeFavorite" : "saveFavorite")} · ${name}`}
      onClick={async () => {
        try { await toggle(id); setFailed(false); }
        catch { setFailed(true); }
      }}><span aria-hidden="true">{active ? "♥" : "♡"}</span></button>
    {failed && <small role="alert">{t("favoriteFailed")}</small>}
  </>;
}
