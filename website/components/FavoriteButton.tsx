"use client";
import { useState } from "react";
import { useFavorites } from "./FavoritesProvider";
import { useLocale } from "./LocaleProvider";
import { CareIcon } from "./design/CareIcon";
import styles from "./MedicineCard.module.css";

export function FavoriteButton({ id, name }: { id: string; name: string }) {
  const { t } = useLocale();
  const { ids, toggle } = useFavorites();
  const active = ids?.includes(id) ?? false;
  const [failed, setFailed] = useState(false);
  const [pending, setPending] = useState(false);
  return <>
    <button className={styles.favorite} type="button" aria-pressed={active} disabled={pending || !ids}
      aria-label={`${t(active ? "removeFavorite" : "saveFavorite")} · ${name}`}
      onClick={async () => {
        setPending(true);
        try { await toggle(id); setFailed(false); }
        catch { setFailed(true); }
        finally { setPending(false); }
      }}><CareIcon name="heart" size={18}/></button>
    {failed && <small className={styles.failure} role="alert">{t("favoriteFailed")}</small>}
  </>;
}
