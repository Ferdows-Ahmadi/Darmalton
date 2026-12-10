"use client";
import { useEffect, useState } from "react";
import { apiFetch, backendProxyPath } from "@/lib/api";
import { productName } from "@/lib/locale";
import { retailPack } from "@/lib/storefront";
import type { Medicine, PageResult } from "@/lib/types";
import { useLocale } from "./LocaleProvider";

export function DemoPrescription({requested,onFile,onError}: {
  requested:string | null; onFile:(file:File | null)=>void; onError:(message:string)=>void;
}) {
  const {locale,t} = useLocale();
  const [options,setOptions] = useState<Medicine[]>([]);
  const [choice,setChoice] = useState("");
  const [busy,setBusy] = useState(false);
  const id = requested || choice || options[0]?.id;
  useEffect(() => {
    if (requested) return;
    const controller = new AbortController();
    apiFetch<PageResult<Medicine>>("medicines/?prescription_required=true&in_stock=true&page_size=12",{signal:controller.signal})
      .then(data=>setOptions(data.results)).catch(()=>{});
    return ()=>controller.abort();
  },[requested]);
  async function sample(outcome: "approve" | "reject") {
    if (!id || busy) return;
    setBusy(true);onFile(null);onError("");
    try {
      const response = await fetch(backendProxyPath(`demo/sample/${outcome}/${encodeURIComponent(id)}`),{cache:"no-store"});
      if (!response.ok || !response.headers.get("Content-Type")?.includes("image/png")) throw Error();
      const blob = await response.blob();
      onFile(new File([blob],"sample-"+outcome+".png",{type:"image/png"}));
    } catch { onError(t("connection")); }
    finally {setBusy(false);}
  }
  return <fieldset className="demo-samples"><legend>{t("demoRx")}</legend>
    {!requested && <label>{t("products")}<select disabled={busy} value={id || ""} onChange={e=>{setChoice(e.target.value);onFile(null);}}>
      {options.map(m=><option value={m.id} key={m.id}>{[productName(m,locale),retailPack(m,locale).strength,m.sku].filter(Boolean).join(" · ")}</option>)}
    </select></label>}
    <div className="actions">{(["approve","reject"] as const).map(result=><button type="button" key={result} disabled={busy || !id}
      className="secondary" onClick={()=>sample(result)}>{t(result==="approve"?"demoApprove":"demoReject")}</button>)}</div>
  </fieldset>;
}
