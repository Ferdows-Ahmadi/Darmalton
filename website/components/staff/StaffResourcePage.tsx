"use client";

import {useState} from "react";
import {useSearchParams} from "next/navigation";
import {useLocale} from "@/components/LocaleProvider";
import {formatMoney,formatNumber} from "@/lib/locale";
import {staffText} from "@/lib/staff-copy";
import {inventoryStatusLabel} from "@/lib/staff-inventory";
import type {PageResult} from "@/lib/types";
import {Pages,useStaffText,useWorklist} from "./worklist";

export type StaffColumn = {
  key: string;
  label: string;
  kind?: "date" | "money" | "status" | "boolean" | "phone";
};
type RecordValue = string | number | boolean | null | undefined;
type StaffRecord = Record<string, RecordValue>;

export function StaffResourcePage({title,description,endpoint,columns,statusOptions=[],actionLabel,actionHref,statusParam="status"}:{
  title:string;description:string;endpoint:string;columns:StaffColumn[];statusOptions?:readonly string[];
  actionLabel?:string;actionHref?:string;statusParam?:string;
}) {
  const {locale}=useLocale();
  const t=useStaffText();
  const local=(label:string)=>staffText(locale,label);
  const query=useSearchParams();
  const initial=query.get("status")||"";
  const [search,setSearch]=useState(()=>(query.get("search")||"").trim().slice(0,120));
  const [status,setStatus]=useState(statusOptions.includes(initial)?initial:"");
  const [page,setPage]=useState(1);
  const [revision,refresh]=useState(0);
  const params=new URLSearchParams({page:String(page)});
  if(search) params.set("search",search);
  if(status) params.set(statusParam,status);
  const {data,failed}=useWorklist<PageResult<StaffRecord>>(endpoint+"?"+params,revision);
  function display(value:RecordValue,kind?:StaffColumn["kind"]) {
    if(value==null || value==="") return "—";
    if(kind==="money") return formatMoney(String(value),locale);
    if(kind==="date") {
      const date=new Date(String(value));
      return Number.isNaN(date.valueOf())?String(value):date.toLocaleDateString(locale,{timeZone:"Asia/Kabul"});
    }
    if(kind==="boolean") return local(value?"بلی":"نخیر");
    if(kind==="status") return local(inventoryStatusLabel(String(value)));
    return String(value);
  }
  return <section className="ops-page">
    <header className="ops-heading">
      <div><h1>{local(title)}</h1><p>{local(description)}</p></div>
      {actionHref && actionLabel && <a className="ops-btn primary" href={actionHref}>{local(actionLabel)}</a>}
    </header>
    <article className="ops-box">
      <form className="ops-filters" role="search" onSubmit={event=>{
        event.preventDefault();setPage(1);setSearch(String(new FormData(event.currentTarget).get("search")||"").trim());
      }}>
        <label>{local("جستجو")}<input type="search" name="search" dir="auto" defaultValue={search} maxLength={120}/></label>
        {!!statusOptions.length && <label>{local("وضعیت")}<select value={status} onChange={e=>{setStatus(e.target.value);setPage(1);}}>
          <option value="">{local("همه وضعیت‌ها")}</option>
          {statusOptions.map(key=><option value={key} key={key}>{display(key,"status")}</option>)}
        </select></label>}
        <button className="ops-btn primary">{local("جستجو")}</button>
        <button type="button" className="ops-btn" onClick={()=>refresh(value=>value+1)}>{local("تازه‌سازی")}</button>
      </form>
      {failed?<p role="alert">{local("اطلاعات این بخش دریافت نشد. اتصال را بررسی کنید.")}</p>:
        !data?<p>{local("در حال دریافت…")}</p>:data.count===0?<p>{local("موردی پیدا نشد")}</p>:<>
          <h2>{t("Results","نتایج","پایلې")} · {formatNumber(data.count,locale)}</h2>
          {data.results.map((record,index)=><dl key={String(record.id||index)} className="ops-totals">
            {columns.map(column=><div key={column.key}><dt>{local(column.label)}</dt><dd>
              <bdi dir={column.kind==="phone"?"ltr":"auto"}>{display(record[column.key],column.kind)}</bdi>
            </dd></div>)}
          </dl>)}
          <Pages page={page} result={data} change={setPage}/>
        </>}
    </article>
  </section>;
}
