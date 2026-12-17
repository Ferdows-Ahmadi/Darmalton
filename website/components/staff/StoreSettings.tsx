"use client";

import {useState, type FormEvent} from "react";
import {apiFetch, ApiError, backendProxyPath} from "@/lib/api";
import {useStaffText,useWorklist} from "./worklist";

type Choice={id:string;name:string};
type Rules={
  opens:string;closes:string;holidays:string[];latitude:string;longitude:string;radius_m:number;
  minimum:string;maximum:string;fee:string;courier_limit:number;support_phone:string;escalation_phone:string;
  support_owner:string;messages:boolean;suspended:boolean;packs:string[]
};
type Site={branch:string;name:string;pharmacy:string;address:string;phone:string;owners:Choice[];policy:Rules|null};
type Settings={branches:Site[];selected:string|null;locked:boolean;revision:number;low_stock:number;warn_days:number;released:boolean;require_photo:boolean;packs:Choice[]};
const path="staff/business/";

export function AndroidDownloads({admin}:{admin:boolean}) {
  const t=useStaffText();
  return <section className="ops-box">
    <h2>{t("Signed Android apps","برنامه‌های اندروید","د انډرایډ اپونه")}</h2>
    <div className="ops-actions">{["customer","courier"].map(key=>
      <div className="ops-actions" key={key}>{key==="customer"?t("Customer","مشتری","پېرودونکی"):t("Courier","پیک","لېږدوونکی")}
        <bdi dir="ltr">{key==="customer"?"1.0.7 (13)":"1.0.5 (6)"}</bdi>
        {(admin?["apk","aab"]:["apk"]).map(ext=><a key={ext} className="ops-btn" href={backendProxyPath("staff/downloads/"+key+"."+ext)} download>{ext.toUpperCase()}</a>)}
      </div>)}</div>
  </section>;
}

export function StoreSettings(){
 const t=useStaffText();
 const [rev,setRev]=useState(0);
 const [chosen,select]=useState("");
 const [message,setMessage]=useState("");
 const [saving,busy]=useState(false);
 const {data,failed}=useWorklist<Settings>(path,rev);
 const site=data?.branches.find(s=>s.branch===(chosen||data.selected))||data?.branches[0];
 if(!data||!site)return <p role="status">{failed||data?t("Branch unavailable. Refresh to retry.","شعبه در دسترس نیست. تازه کنید.","څانګه نشته. تازه یې کړئ."):"…"}</p>;
 const rules=site.policy;
 async function save(e:FormEvent<HTMLFormElement>){
  e.preventDefault();
  if(!data||!site||saving)return;
  const element=e.currentTarget;
  const form=new FormData(element);
  const mode=(e.nativeEvent as SubmitEvent).submitter?.getAttribute("value");
  const payload:Record<string,unknown>={branch:site.branch,revision:data.revision,require_photo:form.has("require_photo"),pause:mode==="pause"};
  for(const field of ["pharmacy","name","phone","address","low_stock","warn_days"]) payload[field]=form.get(field);
  if(mode==="policy"){
    const policy:Record<string,unknown>={holidays:String(form.get("holidays")||"").trim().split(/[,،\s]+/).filter(Boolean),packs:form.getAll("packs"),messages:form.has("messages"),suspended:!data.released||!form.has("accept")};
    for(const field of ["latitude","longitude","radius_m","opens","closes","minimum","maximum","fee","courier_limit","support_phone","escalation_phone","support_owner"])policy[field]=form.get(field);
    payload.policy=policy;
  }
  busy(true);setMessage("");
  try{
    await apiFetch(path,{method:"POST",body:JSON.stringify(payload)});
    setMessage(t("Saved","ذخیره شد","ثبت شو"));setRev(n=>n+1);
  }catch(error){
    const key=error instanceof ApiError?Object.keys(error.fields)[0]:"";
    const field=key?element.elements.namedItem(key):null;
    if(field instanceof HTMLElement)field.focus();
    setMessage(t("Check the branch, dates, opening hours, limits and assigned reviewer. Refresh after concurrent changes.","شعبه، تاریخ، ساعات، حدود و فارمسست را بررسی کنید. پس از تغییر همزمان تازه کنید.","څانګه، نېټې، ساعتونه، حدونه او درمل جوړونکی وګورئ. له بل بدلون وروسته تازه کړئ."));
  }finally{busy(false)}
 }
 return <section className="ops-box">
 <header className="ops-heading"><h2>{t("Pharmacy & delivery","دواخانه و تحویل","درملتون او سپارل")}</h2>
 <select aria-label={t("Branch","شعبه","څانګه")} value={site.branch} onChange={e=>{select(e.target.value);setMessage("")}}>{data.branches.map(b=><option key={b.branch} value={b.branch}>{b.name}</option>)}</select></header>
 <form key={site.branch+rev} className="store-form" onSubmit={save} onChange={()=>setMessage("")}>
 <div className="store-grid">
 <label>{t("Pharmacy name","نام دواخانه","د درملتون نوم")}<input name="pharmacy" maxLength={160} defaultValue={site.pharmacy} required/></label>
 <label>{t("Branch","شعبه","څانګه")}<input name="name" maxLength={160} defaultValue={site.name} required/></label>
 <label>{t("Business phone","شماره تماس","د اړیکې شمېره")}<input name="phone" dir="ltr" type="tel" defaultValue={site.phone}/></label>
 <label>{t("Street address","نشانی","پته")}<input name="address" maxLength={1000} defaultValue={site.address}/></label>
 <label>{t("Low stock at or below","حد موجودی کم","د لږې زېرمې حد")}<input name="low_stock" type="number" min={0} max={1000000} defaultValue={data.low_stock} required/></label>
 <label>{t("Expiry warning in days","هشدار انقضا به روز","د ختمېدو خبرتیا په ورځو")}<input type="number" min={1} max={730} name="warn_days" defaultValue={data.warn_days} required/></label></div>
 <label><input name="require_photo" type="checkbox" defaultChecked={data.require_photo}/> {t("Require a confirmed photograph to publish catalogue changes","برای نشر تغییرات فهرست عکس تأیید شده لازم باشد","د لړلیک بدلون لپاره تایید شوی انځور اړین دی")}</label>
 <div className="ops-actions"><button type="submit" className="ops-btn primary" formNoValidate value="profile" disabled={saving}>{t("Save profile & alerts","ذخیره مشخصات و هشدارها","پېژندنه او خبرتیاوې ثبت کړئ")}</button>
 {rules&&!rules.suspended&&<button type="submit" className="ops-btn" value="pause" formNoValidate disabled={saving}>{t("Pause orders","توقف سفارش","فرمایشونه ودروئ")}</button>}</div>
 {!data.released&&<p>{t("Commercial ordering is locked. Delivery settings can be saved while closed.","سفارش تجارتی بسته است. تنظیمات تحویل ذخیره می‌شود.","سوداګریز فرمایشونه بند دي. د سپارلو امستنې ثبتېږي.")}</p>}
 {(!data.locked||data.selected===site.branch)&&<details id="delivery" open={typeof window!=="undefined"&&window.location.hash==="#delivery"}><summary>{t("Opening hours, delivery area & support","ساعات کار، ساحه تحویل و پشتیبانی","کاري ساعتونه، د سپارلو ساحه او مرسته")}</summary>
 <p>{t("Saving selects this branch for fulfilment. Hours are in Kabul time. The delivery radius is restricted by the approved coverage area.","با ذخیره، همین شعبه برای تحویل انتخاب می‌شود. ساعت کابل و ساحهٔ مجاز اعمال می‌شود.","په ثبت سره دا څانګه د سپارلو لپاره ټاکل کېږي. د کابل وخت او تایید شوې ساحه پلي کېږي.")}</p>
 <div className="store-grid">
 <label>{t("Opens","آغاز کار","پرانیستل")}<input type="time" name="opens" defaultValue={rules?.opens.slice(0,5)} required/></label>
 <label>{t("Closes","ختم کار","تړل")}<input type="time" name="closes" defaultValue={rules?.closes.slice(0,5)} required/></label>
 <label>{t("Holidays • YYYY-MM-DD, …","رخصتی‌ها • YYYY-MM-DD, …","رخصتۍ • YYYY-MM-DD, …")}<input dir="ltr" name="holidays" defaultValue={rules?.holidays.join(", ")}/></label>
 <label>{t("Latitude","عرض جغرافیایی","عرض البلد")}<input name="latitude" type="number" min={-90} max={90} step="0.000001" defaultValue={rules?.latitude} required/></label>
 <label>{t("Longitude","طول جغرافیایی","طول البلد")}<input name="longitude" type="number" min={-180} max={180} step="0.000001" defaultValue={rules?.longitude} required/></label>
 <label>{t("Delivery radius • m","شعاع تحویل • متر","د سپارلو شعاع • متر")}<input name="radius_m" type="number" min={1} defaultValue={rules?.radius_m} required/></label>
 <label>{t("Delivery fee • AFN","هزینه تحویل • افغانی","د سپارلو لګښت • افغانۍ")}<input type="number" min={0} step="0.01" name="fee" defaultValue={rules?.fee} required/></label>
 <label>{t("Minimum • AFN","حداقل • افغانی","لږ تر لږه • افغانۍ")}<input type="number" min={0} step="0.01" name="minimum" defaultValue={rules?.minimum} required/></label>
 <label>{t("Maximum • AFN","حداکثر • افغانی","ډېر تر ډېره • افغانۍ")}<input type="number" min={0.01} step="0.01" name="maximum" defaultValue={rules?.maximum} required/></label>
 <label>{t("Trips per courier","سفر همزمان هر پیک","د هر لېږدوونکي سفرونه")}<input type="number" min={1} max={32767} name="courier_limit" defaultValue={rules?.courier_limit} required/></label>
 <label>{t("Support phone","تماس پشتیبانی","د مرستې شمېره")}<input type="tel" dir="ltr" name="support_phone" placeholder="+93…" pattern="\+[1-9][0-9]{7,14}" defaultValue={rules?.support_phone} required/></label>
 <label>{t("Escalation phone","تماس مسئول","د مسؤل شمېره")}<input type="tel" dir="ltr" name="escalation_phone" placeholder="+93…" pattern="\+[1-9][0-9]{7,14}" defaultValue={rules?.escalation_phone} required/></label>
 <label>{t("Assigned pharmacist","فارمسست مسئول","مسؤل درمل جوړونکی")}<select required name="support_owner" defaultValue={rules?.support_owner||""}><option value="">—</option>{site.owners.map(o=><option key={o.id} value={o.id}>{o.name}</option>)}</select></label>
 </div>
 {!site.owners.length&&<a href="/staff/users">{t("Assign a pharmacist to this branch first","نخست فارمسست را به شعبه تعیین کنید","لومړی دې څانګې ته درمل جوړونکی وټاکئ")}</a>}
 <label><input type="checkbox" name="messages" defaultChecked={rules?.messages}/> {t("Accept support messages during hours","پذیرش پیام در ساعات کار","په کاري وخت کې پیغامونه ومنئ")}</label>
 <fieldset><legend>{t("Eligible packs • 10–15 to open","بسته‌های مجاز • ۱۰ تا ۱۵ برای آغاز","مجازې بستې • د پرانیستلو لپاره ۱۰ تر ۱۵")}</legend>
 <div className="store-list">{data.packs.map(p=><label key={p.id}><input type="checkbox" name="packs" value={p.id} defaultChecked={rules?.packs.includes(p.id)}/> {p.name}</label>)}</div></fieldset>
 {data.released&&<label><input name="accept" type="checkbox" defaultChecked={!!rules&&!rules.suspended}/> {t("Accept orders","پذیرش سفارش","فرمایشونه منل")}</label>}
 <button type="submit" value="policy" className="ops-btn primary" disabled={saving||!site.owners.length}>{t("Save delivery settings","ذخیره تنظیمات تحویل","د سپارلو امستنې ثبت کړئ")}</button>
 </details>}
 {message&&<p role="status">{message}</p>}
 </form></section>
}
