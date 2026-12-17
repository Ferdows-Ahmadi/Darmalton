"use client";

import Image from "next/image";
import Link from "next/link";
import {useSearchParams} from "next/navigation";
import {useEffect, useState} from "react";
import {apiFetch, ApiError, backendProxyPath} from "@/lib/api";
import {useLocale} from "@/components/LocaleProvider";
import {formatMoney} from "@/lib/locale";
import {
  availablePictures, catalogueFilters, matchesCatalogue, type CatalogueFields,
  type CatalogueLog, type CatalogueMatch, type CataloguePreview, type CatalogueRow,
  type PrivateCatalogue, type CataloguePicture,
} from "@/lib/working-catalogue";
import {useStaffText, useWorklist} from "./worklist";
import css from "./CatalogueDesk.module.css";

const endpoint="staff/catalogue/";
type Text=ReturnType<typeof useStaffText>;
type Save=(data:Record<string,unknown>|FormData,id?:string)=>Promise<void>;

function labels(t:Text):CatalogueFields {
  return {
    sku:t("Product code","کد محصول","د توکي کوډ"),
    kind:t("Product type","نوع محصول","د توکي ډول"),
    brand_name:t("Brand · English","نام تجارتی · انگلیسی","سوداګریز نوم · انګلیسي"),
    generic_name:t("Generic · English","نام علمی · انگلیسی","علمي نوم · انګلیسي"),
    brand_name_dari:t("Brand · Dari","نام تجارتی · دری","سوداګریز نوم · دري"),
    generic_name_dari:t("Generic · Dari","نام علمی · دری","علمي نوم · دري"),
    brand_name_pashto:t("Brand · Pashto","نام تجارتی · پشتو","سوداګریز نوم · پښتو"),
    generic_name_pashto:t("Generic · Pashto","نام علمی · پشتو","علمي نوم · پښتو"),
    strength:t("Strength","قوت","قوت"),
    dosage_form:t("Dosage form","شکل دوایی","د درملو بڼه"),
    manufacturer:t("Manufacturer","تولیدکننده","جوړوونکی"),
    category:t("Category","دسته‌بندی","ډله"),
    country_of_manufacture:t("Made in","کشور سازنده","جوړوونکی هېواد"),
    barcode:t("Barcode","بارکد","بارکوډ"),
    selling_price:t("Selling price · AFN","قیمت فروش · افغانی","د پلور بیه · افغانۍ"),
    purchase_cost:t("Private proposed cost · AFN","قیمت خرید پیشنهادی محرمانه · افغانی","د پېر پټه وړاندیز شوې بیه · افغانۍ"),
    pack_size:t("Pack size","اندازه بسته","د بستې اندازه"),
    selling_unit:t("Selling unit","واحد فروش","د پلور واحد"),
    description:t("Description · English","توضیحات · انگلیسی","تشریح · انګلیسي"),
    description_dari:t("Description · Dari","توضیحات · دری","تشریح · دري"),
    description_pashto:t("Description · Pashto","توضیحات · پشتو","تشریح · پښتو"),
    storage_instructions:t("Storage","شرایط نگهداری","د ساتنې لارښوونې"),
    resolution:t("What was verified or corrected?","چه چیز بررسی یا اصلاح شد؟","څه وکتل یا سم شول؟"),
    photos:t("Photos","عکس‌ها","انځورونه"),
    notes:t("Decision and local evidence","تصمیم و سند معتبر محلی","پرېکړه او ځایي سند"),
  };
}

function name(fields:CatalogueFields,locale:string) {
  return (locale==="en"?fields.brand_name:locale==="ps-AF"?fields.brand_name_pashto:fields.brand_name_dari)
    || fields.brand_name || fields.brand_name_dari || fields.brand_name_pashto || fields.generic_name;
}

function state(row:CatalogueRow,t:Text){
  if(row.archived) return t("Archived","آرشیف شده","خوندي شوی");
  if(row.status==="ACTIVE") return t("Published","نشر شده","خپور شوی");
  if(row.status==="RECALLED") return t("Recalled","فراخوان شده","بېرته غوښتل شوی");
  if(row.status==="INACTIVE") return t("Off sale","توقف فروش","پلور بند دی");
  if(!row.linked && row.source) return t("Unresolved","حل ناشده","ناحل شوی");
  return t("Draft","پیش‌نویس","مسوده");
}

function failure(e:unknown,t:Text){
  const failed=t("Check your access and reload before trying again.","دسترسی خود را بررسی کنید و صفحه را دوباره باز کنید.","خپل لاسرسی وګورئ او پاڼه بیا پرانیزئ.");
  if(!(e instanceof ApiError) || e.status>=500) return failed;
  const fieldNames=Object.keys(e.fields).map(k=>labels(t)[k]).filter(Boolean);
  return [t("Could not save","ذخیره نشد","خوندي نشو"), ...fieldNames, ...Object.values(e.fields).flat(), e.message].filter(Boolean).join(" · ");
}

function Photo({reference,alt}:{reference:string;alt:string}) {
  const src = backendProxyPath(reference.startsWith("live:")
    ? "medicine-images/"+reference.slice(5)+"/content/" : endpoint+"?photo="+encodeURIComponent(reference));
  return <a href={src} target="_blank" rel="noreferrer">
    <Image className={css.photo} unoptimized width={192} height={176} src={src} alt={alt}/>
  </a>;
}

function Evidence({pictures}:{pictures:CataloguePicture[]}) {
  const t=useStaffText();
  const [search,setSearch]=useState("");
  return <details className="ops-box">
    <summary>{t("Source photographs","عکس‌های منبع","د سرچینې انځورونه")} · {pictures.length}</summary>
    <p>{t("For comparison only. Open an image to check its label.","صرف برای مقایسه. برای بررسی برچسب، عکس را باز کنید.","یوازې د پرتله کولو لپاره. د لیبل کتلو لپاره انځور پرانیزئ.")}</p>
    <label>{t("Search photographs","جستجوی عکس","انځور ولټوئ")}<input type="search" value={search} onChange={e=>setSearch(e.target.value)}/></label>
    <div className={css.pictures}>{pictures.filter(p=>
      [p.reference,p.title,p.observations,...p.related].join(" ").toLowerCase().includes(search.toLowerCase())
    ).map(p=><figure key={p.reference}>
      <Photo reference={p.reference} alt={p.title}/>
      <figcaption dir="auto">{p.reference} · {p.title}<small>{p.observations}</small><small>{p.related.join(" · ")}</small></figcaption>
    </figure>)}</div>
  </details>;
}

function Workbook({reload}:{reload:()=>void}){
  const t=useStaffText();
  const keys=labels(t);
  const [file,setFile]=useState<File>();
  const [preview,setPreview]=useState<CataloguePreview>();
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  async function submit(){
    if(!file||busy) return;
    const data=new FormData();
    data.set("action","excel");
    data.set("file",file);
    if(preview) data.set("confirm",preview.digest);
    setBusy(true);
    setError("");
    try{
      const response=await apiFetch<CataloguePreview>(endpoint,{method:"POST",body:data});
      if(response.applied) reload();
      else setPreview(response);
    }catch(e){setPreview(undefined);setError(failure(e,t));}
    finally{setBusy(false);}
  }
  return <details className="ops-box">
    <summary>{t("Bulk changes with Excel","تغییرات گروهی با اکسل","په اېکسېل کې ډله‌ییز بدلونونه")}</summary>
    <p>{t("Private file with costs. Edit Drafts only. Keep codes and revisions. Blank cells clear values. New codes need a blank revision. Publishing and lot quantities are separate.",
      "فایل محرمانه شامل قیمت خرید است. تنها ورق Drafts را ویرایش کنید. کد و شماره نسخه را حفظ کنید. خانه خالی مقدار را پاک می‌کند. برای کد جدید نسخه را خالی بگذارید. نشر و مقدار بچ جدا است.",
      "پټ فایل د پېر بیې لري. یوازې Drafts بدل کړئ. کوډونه او نسخې وساتئ. تشه خانه ارزښت لرې کوي. نوي کوډ ته نسخه تشه پرېږدئ. خپرول او د جوپې اندازه جلا دي.")}</p>
    <div className="ops-actions">
      <a className="ops-btn" download="Darmalton-private-drafts.xlsx" href={backendProxyPath(endpoint+"?export=xlsx")}>{t("Export .xlsx","گرفتن فایل اکسل","اېکسېل واخلئ")}</a>
      <label>{t("Updated file","فایل اصلاح شده","سم شوی فایل")}<input type="file" accept=".xlsx" disabled={busy} onChange={e=>{setFile(e.target.files?.[0]);setPreview(undefined);setError("");}}/></label>
      <button className="ops-btn" disabled={!file||busy||preview?.changes.length===0} onClick={()=>submit()}>
        {preview?t("Apply draft changes","ثبت تغییرات پیش‌نویس","د مسودو بدلونونه ثبت کړئ"):t("Preview changes","بررسی تغییرات","بدلونونه وګورئ")}
      </button>
    </div>
    {error&&<p role="alert">{error}</p>}
    {preview&&<div className={css.changes}>
      <b>{t("Changed rows","ردیف‌های تغییر یافته","بدل شوي کتارونه")} · {preview.changes.length}</b>
      {preview.changes.map(c=><p key={c.sku}><bdi>{c.sku}</bdi> · {c.kind==="new"?t("New","جدید","نوی"):c.fields.map(k=>keys[k]).join(" · ")}</p>)}
    </div>}
  </details>;
}

export function CatalogueDesk(){
  const t=useStaffText();
  const {locale}=useLocale();
  const params=useSearchParams();
  const [selected,setSelected]=useState(params.get("sku")||"");
  const [search,setSearch]=useState("");
  const [filter,setFilter]=useState("all");
  const [revision,setRevision]=useState(0);
  const [code,setCode]=useState(params.get("sku")||"");
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const {data,failed}=useWorklist<PrivateCatalogue>(endpoint,revision);
  const row=data?.records.find(r=>r.sku===selected);
  const refresh=()=>setRevision(x=>x+1);
  const saved=t("Saved","ثبت شد","خوندي شو");
  function open(sku:string){
    setSelected(sku);setError("");setNotice("");
    window.scrollTo(0,0);
  }
  async function post(body:Record<string,unknown>|FormData,id?:string){
    if(busy) return;
    setBusy(true);
    setNotice("");setError("");
    try{
      const result=await apiFetch<CatalogueMatch>(id?endpoint+id+"/":endpoint,{
        method:"POST",body:body instanceof FormData?body:JSON.stringify(body)
      });
      setSelected(result.sku);setNotice(saved+" · "+result.sku);
      refresh();
      window.scrollTo(0,0);
    } catch(e){setError(failure(e,t));window.scrollTo(0,0);}
    finally{setBusy(false);}
  }
  const title=t("Medicine catalogue","فهرست دواها","د درملو لړلیک");
  const statuses:CatalogueFields={
    all:t("Current records","اسناد فعلی","اوسني اسناد"),
    drafted:t("Imported drafts","پیش‌نویس‌های وارد شده","واردې شوې مسودې"),
    held:t("Supplier holds at intake","موارد معلق هنگام ورود","د واردولو پر مهال ځنډول شوي"),
    live:t("Published","نشر شده","خپور شوي"),
    review:t("Awaiting review","منتظر بررسی","کتنې ته منتظر"),
    rejected:t("Rejected proposals","پیشنهادهای رد شده","رد شوي وړاندیزونه"),
    incomplete:t("Incomplete","ناتکمیل","نیمګړي"),
    photos:t("No photo","بدون عکس","بې انځوره"),
    prices:t("Missing or disputed prices","قیمت نامعلوم یا متناقض","ناڅرګندې یا بېلابېلې بیې"),
    duplicates:t("Possible duplicates","احتمال تکرار","احتمالي تکرار"),
    archived:t("Archive","آرشیف","خوندي شوي"),
  };
  if(!data) return <section className="ops-page"><h1>{title}</h1>
    {failed?<p role="alert">{t("Check your account and branch assignment.","حساب و صلاحیت شعبه را بررسی کنید.","خپل حساب او د څانګې واک وګورئ.")} <button className="ops-btn" onClick={refresh}>{t("Retry","کوشش دوباره","بیا هڅه")}</button></p>:<p role="status">{t("Loading…","در حال بارگذاری…","راوړل کېږي…")}</p>}
  </section>;
  const rows=data.records.filter(catalogueFilters[filter]).filter(r=>matchesCatalogue(r,search));
  return <section className={"ops-page "+css.desk} aria-busy={busy}>
    {error&&<p className={css.warning} role="alert">{error}</p>}
    {notice&&<p role="status" className={css.done}><bdi>{notice}</bdi></p>}
    {row?<Editor key={row.id+"-"+row.revision} item={row} catalogue={data} busy={busy} post={post} close={()=>open("")}/>:
      <>
        <header className="ops-heading"><div><h1>{title}</h1>
          <small>{t("Save partial information. Only reviewed packs can be published.","معلومات ناتکمیل را ذخیره کنید. نشر بسته به تأیید نیاز دارد.","نیمګړي معلومات خوندي کړئ. یوازې کتل شوې بسته خپرېدای شي.")}</small>
        </div>
        <div className="ops-actions">
          <button className="ops-btn" disabled={busy} onClick={refresh}>{t("Reload","تازه‌سازی","تازه کړئ")}</button>
          <button className="ops-btn primary" disabled={busy} onClick={()=>post({action:"create"})}>{t("New blank draft","پیش‌نویس خالی جدید","نوې تشه مسوده")}</button>
        </div></header>
        <details className="ops-box" open={!!selected}>
          <summary>{t("Open or create by product code","باز کردن یا ساختن با کد محصول","په کوډ توکی پرانیزئ یا جوړ کړئ")}</summary>
          <div className="ops-actions">
            <label>{labels(t).sku}<input value={code} maxLength={64} dir="ltr" onChange={e=>setCode(e.target.value)}/></label>
            <button className="ops-btn" disabled={busy||!code.trim()} onClick={()=>post({action:"open",sku:code.trim()})}>{t("Open existing product","باز کردن محصول فعلی","اوسنی توکی پرانیزئ")}</button>
            <button className="ops-btn" disabled={busy||!code.trim()} onClick={()=>post({action:"create",sku:code.trim()})}>{t("Create draft with code","ساخت پیش‌نویس با کد","په کوډ مسوده جوړه کړئ")}</button>
          </div>
        </details>
        <Workbook reload={()=>{setNotice(saved);refresh();}}/>
        {data.historical&&<details className="ops-box">
          <summary>{t("Owner · historical source","مالک · منبع سابق","مالک · پخوانۍ سرچینه")}</summary>
          <p>{t("Includes private supplier costs and historical lot quantities. Verify physical stock separately.",
            "شامل قیمت خرید محرمانه و تعداد قبلی بچ‌ها است. موجودی فزیکی را جداگانه بررسی کنید.",
            "پټې د پېر بیې او د پخوانیو جوپو شمېرې لري. فزیکي زېرمه جلا وګورئ.")}</p>
          <a className="ops-link" download="Darmalton-private-historical.xlsx" href={backendProxyPath(endpoint+"?export=original")}>
            {t("Download original workbook","گرفتن فایل اصلی اکسل","اصلي اېکسېل واخلئ")}
          </a>
        </details>}
        <Evidence pictures={data.photos.filter(p=>!p.proposal_id)}/>
        <section className="ops-box">
          <div className={css.filters}>
            <label>{t("Code, name or barcode","کد، نام یا بارکد","کوډ، نوم یا بارکوډ")}
              <input type="search" value={search} dir="auto" onChange={e=>setSearch(e.target.value)}/>
            </label>
            <label>{t("Show","نمایش","وښایئ")}
              <select value={filter} onChange={e=>setFilter(e.target.value)}>
                {Object.entries(statuses).map(([key,label])=><option key={key} value={key}>{label} · {data.records.filter(catalogueFilters[key]).length}</option>)}
              </select>
            </label>
          </div>
          <h2>{statuses[filter]} · {rows.length}</h2>
          {rows.map(r=><button className={css.pack} key={r.id} disabled={busy} onClick={()=>open(r.sku)}>
            <span><strong><bdi>{name(r.fields,locale)||r.sku} {r.fields.strength}</bdi></strong>
              <small><bdi>{[r.sku,r.fields.manufacturer,r.fields.pack_size].filter(Boolean).join(" · ")}</bdi></small>
              {r.source&&<small dir="auto">{r.source.label}</small>}
            </span>
            <span>{state(r,t)}{r.pending&&<small>{statuses.review}</small>}{r.rejected&&<small>{statuses.rejected}</small>}</span>
            <span>{r.approved_price?formatMoney(r.approved_price,locale):"—"}<small>{labels(t).photos} · {r.photos.length}</small></span>
          </button>)}
          {!rows.length&&<p>{t("No results. Change the filter or search.","نتیجه‌ای نیست. جستجو یا فیلتر را تغییر دهید.","پایله نشته. لټون یا فلټر بدل کړئ.")}</p>}
        </section>
      </>}
  </section>;
}

function Source({item,catalogue}:{item:CatalogueRow;catalogue:PrivateCatalogue}){
  const t=useStaffText();
  const source=item.source;
  const l=labels(t);
  if(!source) return null;
  const legends:CatalogueFields={
    A:l.sku,B:l.brand_name,C:l.generic_name,D:l.brand_name_dari,E:l.strength,F:l.dosage_form,G:l.category,H:l.manufacturer,
    I:l.country_of_manufacture,J:l.pack_size,K:t("Supplier Rx note","یادداشت نسخه تأمین‌کننده","د نسخې په اړه د عرضه کوونکي یادښت"),L:l.selling_price,N:l.barcode,O:l.description,P:l.storage_instructions,Q:t("Status","وضعیت","حالت"),
  };
  const pictures=catalogue.photos.filter(p=>source.comparison.includes(p.reference)||p.reference===source.confirmed||p.related.includes(item.sku));
  return <section className="ops-box">
    <h2>{t("Supplier evidence","اسناد تأمین‌کننده","د عرضه کوونکي اسناد")} {source.row&&" · "+source.row}</h2>
    <strong dir="auto">{source.label}</strong>
    <p dir="auto">{source.question}</p>
    <small dir="auto">{source.flags.join(" · ")}</small>
    <p>{t("Supplier prices are unverified. Check the approved selling price before changing it.","قیمت‌های تأمین‌کننده تأیید نشده‌اند. قیمت فروش تأییدشده را پیش از تغییر بررسی کنید.","د عرضه کوونکي بیې ناتایید دي. د بدلون مخکې تایید شوې بیه وګورئ.")}</p>
    <div className={css.grid}>
      <div>{t("Approved · AFN","تأیید شده · افغانی","تایید شوې · افغانۍ")} <b>{item.approved_price||"—"}</b></div>
      <div>{t("Supplier · AFN","تأمین‌کننده · افغانی","عرضه کوونکی · افغانۍ")} <b>{source.sale||"—"}</b></div>
      <div>{t("Supplier lot · AFN","بچ تأمین‌کننده · افغانی","د عرضه کوونکي جوپه · افغانۍ")} <b>{source.batch_sale||"—"}</b></div>
    </div>
    <details><summary>{t("Original worksheet row","ردیف اصلی اکسل","اصلي کتار")}</summary>
      <dl className={css.grid}>{Object.entries(source.origin).map(([key,value])=><div key={key}>
        <dt><small>{legends[key]||key}</small></dt><dd><bdi>{String(value??"")||"—"}</bdi></dd>
      </div>)}</dl>
    </details>
    {!!pictures.length&&<Evidence pictures={pictures}/>}
  </section>;
}

function Editor({item, catalogue, close, post, busy}:{
  item:CatalogueRow;catalogue:PrivateCatalogue;close:()=>void;post:Save;busy:boolean;
}){
  const t=useStaffText();
  const l=labels(t);
  const {locale}=useLocale();
  const [fields,setFields]=useState(item.fields);
  const [photos,setPhotos]=useState(item.photos);
  const [notes,setNotes]=useState("");
  const [verified,setVerified]=useState(false);
  const [classification,setClassification]=useState("");
  const [upload,setUpload]=useState<File>();
  const dirty=Object.keys(fields).some(k=>fields[k]!==item.fields[k])||JSON.stringify(photos)!==JSON.stringify(item.photos);
  const available=availablePictures(item,catalogue.photos).filter(p=>!photos.includes(p.reference));
  const other=fields.kind==="other";
  const title=name(fields,locale)||t("Untitled","بی‌نام","بې نومه");
  const history=useWorklist<CatalogueLog>(endpoint+item.id+"/",item.revision);
  const blocked=!!item.missing.length || !!item.duplicates.length;
  const changes=t("Save changes before uploading photos or deciding.","پیش از بارگذاری عکس یا تصمیم، تغییرات را ثبت کنید.","د انځور پورته کولو یا پرېکړې مخکې بدلونونه خوندي کړئ.");
  useEffect(()=>{
    if(!dirty) return;
    function warn(event:BeforeUnloadEvent){event.preventDefault();}
    window.addEventListener("beforeunload",warn);
    return ()=>window.removeEventListener("beforeunload",warn);
  },[dirty]);
  function set(key:string,value:string){setFields(prev=>({...prev,[key]:value}));}
  function action(verb:string,values:Record<string,unknown>={}){
    return post({action:verb,revision:item.revision,...values},item.id);
  }
  function input(key:string,area=false) {
    const choices=catalogue.choices[key];
    const amount=key==="selling_price"||key==="purchase_cost";
    return <label key={key}>{l[key]}
      {area?<textarea dir="auto" value={fields[key]||""} maxLength={key==="resolution"?460:key==="storage_instructions"?1500:4000} onChange={e=>set(key,e.target.value)}/>:
      <input type="text" dir={amount?"ltr":"auto"} inputMode={amount?"decimal":"text"} list={choices?key:undefined}
        value={fields[key]||""} onChange={e=>set(key,e.target.value)}/>}
      {choices&&<datalist id={key}>{choices.map(value=><option value={value} key={value}/>)}</datalist>}
    </label>;
  }
  function sendPhoto(){
    if(!upload||dirty) return;
    const data=new FormData();
    data.append("action","upload");
    data.append("photo",upload);
    data.append("revision",String(item.revision));
    post(data,item.id);
  }
  const decisionDisabled=busy||dirty||!notes.trim()||item.rejected;
  const verbs:CatalogueFields={
    CREATE:t("Created","ایجاد شد","جوړ شو"),OPEN:t("Added to review","برای بررسی اضافه شد","کتنې ته ورزیات شو"),
    SAVE:t("Saved draft","ثبت پیش‌نویس","مسوده خوندي شوه"),UPLOAD:t("Photo added","افزودن عکس","انځور زیات شو"),
    CONVERT:t("Linked product","ساخت محصول","توکی جوړ شو"),REJECT:t("Rejected","رد شد","رد شو"),
    ARCHIVE:t("Archived","آرشیف شد","خوندي شو"),RESTORE:t("Restored","بازگردانده شد","بیا راوړل شو"),
    REFRESH:t("Reloaded from catalogue","تازه‌سازی از فهرست","له لړلیک تازه شو"),PUBLISH:t("Published","نشر شد","خپور شو"),
  };
  const supplierIds=item.source?.flags||[];
  const flagged=supplierIds.some(k=>k==="POSSIBLE DUPLICATE"||k==="SHARED BARCODE");
  const save=<button className="ops-btn primary" type="button" disabled={busy||!dirty}
    onClick={()=>action("save",{fields,photos})}>{t("Save draft","ثبت پیش‌نویس","مسوده خوندي کړئ")}</button>;
  return <>
    <header className="ops-heading">
      <div><h1><bdi>{title}</bdi></h1><small><bdi>{item.sku}</bdi> · {state(item,t)} · {item.revision}</small></div>
      <div className="ops-actions">
        <button className="ops-btn" disabled={busy} onClick={()=>{
          if(!dirty||window.confirm(t("Leave without saving?","بدون ثبت خارج می‌شوید؟","له خوندي کولو پرته ووځئ؟"))) close();
        }}>{t("Back to list","برگشت به فهرست","بېرته لړلیک ته")}</button>
        {!item.archived&&save}
        {item.archived&&<button className="ops-btn primary" disabled={busy} onClick={()=>action("restore")}>{t("Restore for review","بازگردانی برای بررسی","کتنې ته بېرته راوړئ")}</button>}
      </div>
    </header>
    <div className={css.layout}>
      <div className={css.sections}>
        <section className="ops-box">
          <h2>{t("Completion checklist","فهرست تکمیل معلومات","د بشپړولو لړ")}</h2>
          {item.rejected&&<p className={css.warning}>{t("Proposal rejected. Check recent decisions and save your corrections.","پیشنهاد رد شد. تصامیم اخیر را ببینید و اصلاحات را ثبت کنید.","وړاندیز رد شو. وروستۍ پرېکړې وګورئ او سمونونه خوندي کړئ.")}</p>}
          {item.missing.length?<p>{t("Needed to publish","برای نشر ضروری است","د خپرولو لپاره اړین")} · {item.missing.map(key=>l[key]).join(" · ")}</p>
            :<p>{t("Required details saved. Verify the exact pack and dispensing decision.","جزئیات ضروری ثبت شد. بسته دقیق و شرایط فروش را بررسی کنید.","اړین معلومات خوندي شول. کره بسته او د پلور شرطونه وګورئ.")}</p>}
          {(item.duplicates.length>0||flagged)&&<p className={css.warning}>{t("Check possible duplicate or shared barcode","تکرار احتمالی یا بارکد مشترک را بررسی کنید","احتمالي تکرار یا ګډ بارکوډ وګورئ")} · <bdi>{item.duplicates.join(" · ")}</bdi></p>}
          <small>{t("Optional details","معلومات اختیاری","اختیاري معلومات")} · {["barcode","brand_name_dari","brand_name_pashto","description","photos"].map(k=>
            ((k==="photos"?item.photos.length:item.fields[k])?"✓ ":"○ ")+l[k]).join(" · ")}</small>
          {dirty&&<strong role="status">{changes}</strong>}
        </section>
        <Source item={item} catalogue={catalogue}/>
        {!item.archived&&<fieldset className={css.sections} disabled={busy}>
          <section className="ops-box">
            <h2>{t("Names and identity","نام‌ها و مشخصات","نومونه او پېژندنه")}</h2>
            <label>{l.kind}<select value={fields.kind||""} onChange={e=>set("kind",e.target.value)}>
              <option value="">{t("Unknown","نامعلوم","نامعلوم")}</option>
              <option value="medicine">{t("Medicine","دوا","درمل")}</option>
              <option value="other">{t("Other product","سایر محصولات","نور توکي")}</option>
            </select></label>
            <div className={css.grid}>{["brand_name","generic_name","brand_name_dari","generic_name_dari","brand_name_pashto","generic_name_pashto"].map(k=>input(k))}</div>
          </section>
          <section className="ops-box">
            <h2>{t("Pack and pricing","بسته و قیمت","بسته او بیه")}</h2>
            <div className={css.grid}>{["strength","dosage_form","pack_size","selling_unit","manufacturer","category","country_of_manufacture","barcode","selling_price","purchase_cost"].map(k=>input(k))}</div>
            <small>{t("Leave unknown values blank. Enter confirmed purchase costs when receiving a lot.","معلومات نامعلوم را خالی بگذارید. قیمت خرید قطعی را هنگام دریافت بچ وارد کنید.","ناڅرګند معلومات تش پرېږدئ. د پېر کره بیه د جوپې اخیستو پر وخت ولیکئ.")}</small>
          </section>
          <section className="ops-box">
            <h2>{t("Descriptions and review","توضیحات و بررسی","تشریح او کتنه")}</h2>
            {["description","description_dari","description_pashto","storage_instructions","resolution"].map(k=>input(k,true))}
          </section>
          <section className="ops-box">
            <h2>{l.photos} · {photos.length}</h2>
            <div className={css.pictures}>
              {photos.map((reference,index)=><figure key={reference}>
                <Photo reference={reference} alt={title}/>
                {index===0?<strong>{t("Main photo","عکس اصلی","اصلي انځور")}</strong>:
                  <button className="ops-btn" onClick={()=>setPhotos([reference,...photos.filter(p=>p!==reference)])}>{t("Make main photo","انتخاب عکس اصلی","اصلي انځور کړئ")}</button>}
                <button className="ops-btn" onClick={()=>setPhotos(photos.filter(p=>p!==reference))}>{t("Remove","برداشتن","لرې کول")}</button>
              </figure>)}
              {available.map(p=><figure key={p.reference}>
                <Photo reference={p.reference} alt={p.title}/>
                <button className="ops-btn" onClick={()=>setPhotos([...photos,p.reference])}>{t("Add to draft","افزودن به پیش‌نویس","مسودې ته زیات کړئ")}</button>
              </figure>)}
            </div>
            <label>{t("Exact pack photo · JPG, PNG, WebP · 5 MB","عکس بسته دقیق · حداکثر ۵ میگابایت","د کره بستې انځور · تر ۵ مېګابایټه")}
              <input type="file" accept="image/jpeg,image/png,image/webp" disabled={dirty} onChange={e=>setUpload(e.target.files?.[0])}/>
            </label>
            <div className="ops-actions">
              <button className="ops-btn" disabled={dirty||!upload} onClick={sendPhoto}>{t("Upload privately","بارگذاری محرمانه","په پټه پورته کړئ")}</button>
              {save}
            </div>
            {dirty&&<small>{changes}</small>}
          </section>
        </fieldset>}
      </div>
      <aside className={css.sections}>
        <section className="ops-box">
          <h2>{t("Customer card preview","پیش‌نمایش کارت مشتری","د پېرودونکي کارت ته کتنه")}</h2>
          <article className={css.preview}>
            {photos.length?<Photo reference={photos[0]} alt={title}/>:<div className={css.empty}>{t("No photo","بدون عکس","بې انځوره")}</div>}
            <h3><bdi>{title} {fields.strength}</bdi></h3>
            <small><bdi>{[fields.dosage_form,fields.pack_size,fields.manufacturer].filter(Boolean).join(" · ")}</bdi></small>
            <strong>{formatMoney(fields.selling_price||null,locale)} {fields.selling_unit&&" · "+fields.selling_unit}</strong>
          </article>
          <small>{t("Publication does not add stock or open ordering.","نشر، موجودی را افزایش نمی‌دهد و سفارش را فعال نمی‌کند.","خپرول زېرمه نه زیاتوي او فرمایشونه نه پرانیزي.")}</small>
          {catalogue.clinical&&item.linked&&!dirty&&<Link className="ops-link" href={(other?"/staff/products":"/staff/medicines")+"?sku="+encodeURIComponent(item.sku)}>
            {t("View stock and batches","دیدن موجودی و بچ‌ها","زېرمه او جوپې وګورئ")}
          </Link>}
        </section>
        {!item.archived&&catalogue.clinical&&<section className="ops-box">
          <h2>{t("Pharmacist decision","تصمیم فارمسست","د درملپوه پرېکړه")}</h2>
          {dirty&&<small>{changes}</small>}
          <label>{l.notes}<textarea maxLength={300} dir="auto" value={notes} onChange={e=>setNotes(e.target.value)}/></label>
          <div className="ops-actions">
            <button className="ops-btn" disabled={decisionDisabled} onClick={()=>action("reject",{notes})}>{t("Reject proposal","رد پیشنهاد","وړاندیز رد کړئ")}</button>
            {!item.linked&&<button className="ops-btn" disabled={decisionDisabled} onClick={()=>action("convert",{notes})}>
              {t("Create unpublished product","ساخت محصول بدون نشر","ناخپور شوی توکی جوړ کړئ")}
            </button>}
          </div>
          <label>{t("Dispensing classification","شرایط فروش","د پلور شرطونه")}<select value={classification} onChange={e=>setClassification(e.target.value)}>
            <option value="">{t("Unverified","بررسی نشده","ناکتل شوی")}</option>
            <option value="prescription">{t("Prescription required","نیازمند نسخه","نسخه اړینه ده")}</option>
            <option value="non_prescription">{t("Non-prescription","بدون نسخه","بې نسخې")}</option>
          </select></label>
          <label className={css.check}><input type="checkbox" checked={verified} onChange={e=>setVerified(e.target.checked)}/>
            {t("I verified the exact pack, local dispensing rules, price, photo matches and rights.",
              "بسته دقیق، شرایط فروش محلی، قیمت، مطابقت عکس‌ها و حق استفاده را بررسی کردم.",
              "کره بسته، د پلور ځایي اصول، بیه، د انځورونو سمون او حقونه مې وکتل.")}
          </label>
          <button className="ops-btn primary" disabled={decisionDisabled||!classification||!verified||blocked} onClick={()=>action("publish",{notes,classification,verified})}>
            {t("Approve and publish","تأیید و نشر","تایید او خپرول")}
          </button>
        </section>}
        {!item.archived&&<section className="ops-box">
          <h2>{t("Manage record","مدیریت سند","سند سمبال کړئ")}</h2>
          {item.linked&&<button className="ops-btn" disabled={busy||dirty} onClick={()=>{
            if(window.confirm(t("Replace proposed pack details and photos with the linked record?","جزئیات پیشنهادی و عکس‌ها با معلومات محصول فعلی جایگزین شوند؟","وړاندیز شوي معلومات او انځورونه په اوسني سند بدل شي؟"))) action("refresh");
          }}>{t("Reload linked product","بازیابی از محصول فعلی","اوسنی توکی بیا راولئ")}</button>}
          {(!item.linked||catalogue.clinical)&&<button className="ops-btn" disabled={busy||dirty} onClick={()=>{
            if(window.confirm(t("Archive and remove this product from sale?","این محصول آرشیف و از فروش خارج شود؟","دا توکی خوندي او له پلوره لرې شي؟"))) action("archive",{notes});
          }}>{t("Archive","آرشیف","خوندي کول")}</button>}
        </section>}
        <section className="ops-box">
          <h2>{t("Recent decisions","تصامیم اخیر","وروستۍ پرېکړې")}</h2>
          {history.failed&&<p role="alert">{t("Reload to view history","برای دیدن سابقه دوباره باز کنید","د تاریخچې لپاره بیا پرانیزئ")}</p>}
          {history.data?.history.length===0&&<small>{t("No decisions yet","هنوز تصمیمی ثبت نشده","تر اوسه پرېکړه نشته")}</small>}
          {history.data?.history.map(r=><div key={r.action+r.date}>
            <strong>{verbs[r.action]||r.action}</strong> · <bdi>{r.reviewer}</bdi>
            <small>{new Date(r.date).toLocaleString(locale)}</small>
            <p dir="auto">{r.notes}</p>
          </div>)}
        </section>
      </aside>
    </div>
  </>;
}
