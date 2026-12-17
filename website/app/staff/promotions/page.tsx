"use client";
import {useState,type FormEvent} from "react";
import {useStaffProfile} from "@/components/staff/StaffShell";
import {useStaffText,useWorklist} from "@/components/staff/worklist";
import {apiFetch} from "@/lib/api";

type Offer={id:string;updated_at:string;medicine:string;branch:string;channel:string;name:string;fixed_off:string|null;percent_off:string|null;starts_at:string;ends_at:string;enabled:boolean};
type Options={offers:Offer[];branches:{id:string;name:string}[];packs:{id:string;sku:string;brand_name:string;strength:string;pack_size:string}[]};
const endpoint="staff/promotions/";
function kabul(iso?:string){
  if(!iso)return "";
  return new Date(Date.parse(iso)+270*60000).toISOString().slice(0,16);
}

export default function Promotions(){
 const t=useStaffText();
 const admin=useStaffProfile().role==="ADMIN";
 const [revision,refresh]=useState(0);
 const [busy,setBusy]=useState(false);
 const [message,setMessage]=useState("");
 const {data,failed}=useWorklist<Options>(admin?endpoint:"",revision);
 const [edit,pick]=useState<Offer>();
 async function save(event:FormEvent<HTMLFormElement>){
   event.preventDefault();
   if(busy)return;
   const form=new FormData(event.currentTarget);
   const fixed=form.get("kind")==="fixed";
   const date=(field:string)=>new Date(String(form.get(field))+":00+04:30").toISOString();
   const payload={
    ...(edit&&{id:edit.id,updated_at:edit.updated_at}),
    name:form.get("name"),branch:edit?.branch??form.get("branch"),
    medicine:edit?.medicine??form.get("medicine"),channel:edit?.channel??form.get("channel"),
    percent_off:fixed?null:form.get("amount"),fixed_off:fixed?form.get("amount"):null,
    starts_at:date("start"),ends_at:date("end"), enabled:form.has("enabled")
   };
   setBusy(true); setMessage("");
   try{
     await apiFetch(endpoint,{method:"POST",body:JSON.stringify(payload)});
     setMessage(t("Saved","ثبت شد","ثبت شو"));pick(undefined);refresh(v=>v+1);
   }catch{
     setMessage(t("Check eligibility, amount and overlapping dates. Refresh before retrying.","اهلیت، مبلغ و تداخل تاریخ‌ها را بررسی و صفحه را تازه کنید.","وړتیا، اندازه او نېټې وګورئ او پاڼه تازه کړئ."));
   }finally{setBusy(false)}
 }
 if(!admin||failed)return <p role="alert">{t("Branch finance access required.","دسترسی مالی شعبه ضروری است.","د څانګې مالي لاسرسی اړین دی.")}</p>;
 if(!data)return <p role="status">…</p>;
 return <section className="ops-page">
   <header className="ops-heading"><h1>{t("Discounts","تخفیف‌ها","تخفیفونه")}</h1><button className="ops-btn" onClick={()=>{pick(undefined);refresh(v=>v+1)}}>{t("New","جدید","نوی")}</button></header>
   {message&&<p role="status">{message}</p>}
   <form className="ops-box" key={edit?.id??revision} onSubmit={save}>
    <div className="ops-grid">
    <label>{t("Name","نام","نوم")}<input name="name" required maxLength={160} defaultValue={edit?.name}/></label>
    <label>{t("Branch","شعبه","څانګه")}<select name="branch" required disabled={!!edit} defaultValue={edit?.branch}>{data.branches.map(b=><option key={b.id} value={b.id}>{b.name}</option>)}</select></label>
    <label>{t("Eligible pack","بسته مجاز","وړ بسته")}<select name="medicine" required disabled={!!edit} defaultValue={edit?.medicine??""}>
      <option value="">—</option>
      {edit&&!data.packs.some(p=>p.id===edit.medicine)&&<option value={edit.medicine}>{edit.medicine}</option>}
      {data.packs.map(p=><option key={p.id} value={p.id}>{[p.sku,p.brand_name,p.strength,p.pack_size].join(" · ")}</option>)}</select></label>
    <label>{t("Channel","کانال","چینل")}<select name="channel" disabled={!!edit} defaultValue={edit?.channel}><option value="web">{t("Website","وب‌سایت","وېبپاڼه")}</option><option value="mobile">{t("App","اپلیکیشن","اپلېکېشن")}</option></select></label>
    <label>{t("Reduction","کاهش","کمول")}<select name="kind" defaultValue={edit?.fixed_off?"fixed":"percent"}><option value="percent">%</option><option value="fixed">AFN</option></select></label>
    <label>{t("Value","مقدار","اندازه")}<input name="amount" type="number" min="0.01" required step="0.01" defaultValue={edit?.fixed_off??edit?.percent_off??""}/></label>
    <label>{t("Starts · Kabul","آغاز · کابل","پیل · کابل")}<input name="start" dir="ltr" type="datetime-local" required defaultValue={kabul(edit?.starts_at)}/></label>
    <label>{t("Ends · Kabul","پایان · کابل","پای · کابل")}<input name="end" dir="ltr" type="datetime-local" required defaultValue={kabul(edit?.ends_at)}/></label>
    </div>
    <div className="ops-actions"><label><input type="checkbox" name="enabled" defaultChecked={edit?.enabled}/>{t("Enabled during this period","فعال در این دوره","په دې موده کې فعال")}</label>
    <button className="ops-btn primary" disabled={busy}>{t("Save","ذخیره","خوندي کول")}</button></div>
   </form>
   {data.offers.map(row=><button key={row.id} className="ops-box" disabled={busy} onClick={()=>pick(row)}>
    <strong>{row.name} · {row.fixed_off?row.fixed_off+" AFN":row.percent_off+"%"}</strong>
    <bdi>{row.channel} · {kabul(row.starts_at)} – {kabul(row.ends_at)}</bdi>
    {row.enabled?t("Enabled","فعال","فعال"):t("Disabled","غیرفعال","غیرفعال")}
   </button>)}
 </section>
}
