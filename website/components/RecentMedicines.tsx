"use client";
import { useEffect, useState } from "react";
import { apiFetch } from "@/lib/api";
import { groupMedicineFamilies } from "@/lib/storefront";
import type { Medicine, PageResult } from "@/lib/types";
import { useCustomerSession } from "./AuthStateProvider";
import { useLocale } from "./LocaleProvider";
import { MedicineCard } from "./MedicineCard";
import { MedicineGrid } from "./MedicineGrid";

function historyKey(owner: string | null) { return "darmalton_recent:" + (owner || "guest"); }
function recent(key: string): string[] { return JSON.parse(sessionStorage.getItem(key) || "[]"); }

export function RecordMedicineView({id}: {id:string}) {
  const {owner, authenticated} = useCustomerSession();
  useEffect(() => {
    if (authenticated && !owner) return;
    try {
      const key = historyKey(owner);
      sessionStorage.setItem(key, JSON.stringify([id, ...recent(key).filter(old=>old!==id)].slice(0,24)));
    } catch { /* Viewing remains available with browser storage disabled. */ }
  }, [authenticated, id, owner]);
  return null;
}

export function RecentMedicines({excludeFamilies=[]}: {excludeFamilies?:string[]}) {
  const {owner,authenticated} = useCustomerSession();
  const {t} = useLocale();
  const [state,setState] = useState<{key:string; rows:Medicine[]} | null>(null);
  const key = historyKey(owner);
  useEffect(() => {
    if (authenticated && !owner) return;
    const controller = new AbortController();
    async function load() {
      const ids = recent(key);
      if (!ids.length) return;
      const query = new URLSearchParams({ids:ids.join(","),page_size:"24", family_listing:"false"});
      const page = await apiFetch<PageResult<Medicine>>(`medicines/?${query}`,{signal:controller.signal});
      const rows = ids.flatMap(id => page.results.filter(m=>m.id===id));
      if (!controller.signal.aborted) setState({key,rows:groupMedicineFamilies(rows).slice(0,6).map(f=>f.medicine)});
    }
    void load().catch(()=>{});
    return ()=>controller.abort();
  },[authenticated,key,owner]);
  const rows = state?.key === key ? state.rows.filter(m=>!excludeFamilies.includes(m.family_code || "sku:" + m.sku)) : [];
  if (!rows.length) return null;
  return <section className="recent-medicines"><h2>{t("recentlyViewed")}</h2><MedicineGrid>
    {rows.map(m=><MedicineCard key={m.id} medicine={m}/>)}
  </MedicineGrid></section>;
}
