"use client";
import {useState, type FormEvent} from "react";
import {useStaffProfile} from "./StaffShell";
import {useWorklist,useStaffText,useWorklistActions} from "./worklist";

type Lot={id:string;name:string;strength:string;branch:string;number:string;manufactured:string|null;expiry:string;reserved:number;quantity:number;updated:string};
export function LotRegister(){
 const user=useStaffProfile();
 const t=useStaffText();
 const [open,setOpen]=useState(false);
 const [query,search]=useState("");
 const [stock,setStock]=useState(false);
 const {revision,message,busy,submit}=useWorklistActions();
 const {data,failed}=useWorklist<Lot[]>(open?"staff/lots/":"",revision);
 if(!user.can_review_prescriptions)return null;
 async function correct(event:FormEvent<HTMLFormElement>,row:Lot){
   event.preventDefault();
   const f=new FormData(event.currentTarget);
   await submit("staff/lots/"+row.id+"/",{...Object.fromEntries(f),manufactured:f.get("manufactured")||null,updated:row.updated});
 }
 const rows=data?.filter(row=>(!stock||row.reserved>0)&&[row.name,row.strength,row.branch,row.number].join(" ").toLowerCase().includes(query.toLowerCase()));
 return <details className="ops-box store-form" onToggle={e=>setOpen(e.currentTarget.open)}>
 <summary>{t("Lot dates, reservations & corrections","تاریخ، رزرو و اصلاح بچ‌ها","د جوپو نېټې، ساتنې او سمونې")}</summary>
 <p>{t("Only lots without allocations or recalls may be corrected. Corrections quarantine stock until reinspection.","فقط بچ بدون تخصیص و فراخوان اصلاح می‌شود. پس از اصلاح تا بررسی مجدد قرنطین است.","یوازې بې تخصیص او بې فراخوانه جوپې سمېږي. تر بیا کتنې پورې قرنطین کېږي.")}</p>
 <div className="ops-actions"><label>{t("Find lot","جستجوی بچ","جوپه ولټوئ")} <input type="search" value={query} onChange={e=>search(e.target.value)}/></label>
 <label><input type="checkbox" checked={stock} onChange={e=>setStock(e.target.checked)}/> {t("Reserved","رزرو شده","ساتل شوي")}</label></div>
 <p role="status">{failed?t("Refresh to retry","دوباره تازه کنید","بیا تازه کړئ"):message}</p>
 {rows?.length===0&&<p>{t("No matching lots","بچ یافت نشد","جوپه نشته")}</p>}
 {rows?.map(row=><details key={row.id+row.updated}><summary><bdi>{row.name} {row.strength} · {row.branch} · {row.number} · {row.expiry}</bdi> · {t("On hand","موجود","شته")} {row.quantity} · {t("Reserved","رزرو","ساتل شوي")} {row.reserved}</summary>
 <form onSubmit={e=>correct(e,row)} className="store-grid">
 <label>{t("Lot","بچ","جوپه")}<input name="number" maxLength={100} required defaultValue={row.number}/></label>
 <label>{t("Manufactured","تولید","تولید")}<input name="manufactured" type="date" defaultValue={row.manufactured||""}/></label>
 <label>{t("Expiry","انقضا","پای")}<input name="expiry" type="date" required defaultValue={row.expiry}/></label>
 <label>{t("Reason","دلیل","لامل")}<input name="reason" maxLength={240} required/></label>
 <button className="ops-btn" disabled={busy||row.reserved>0}>{t("Correct and quarantine","اصلاح و قرنطین","سمول او قرنطین")}</button></form></details>)}
 </details>
}
