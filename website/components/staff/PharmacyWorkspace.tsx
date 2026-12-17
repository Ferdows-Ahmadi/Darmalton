"use client";

import {useEffect, useState, type ComponentProps} from "react";
import Link from "next/link";
import {useSearchParams} from "next/navigation";
import {useStaffProfile} from "./StaffShell";
import {useLocale} from "@/components/LocaleProvider";
import {StaffCatalogueManager} from "./StaffCatalogueManager";
import {StaffIcon} from "./StaffIcon";
import {Pages, useStaffText, useWorklist} from "./worklist";
import {PharmacyEditor, PackPhoto, useLotLabels} from "./PharmacyEditor";
import {formatMoney,formatNumber} from "@/lib/locale";
import {batchActions,pharmacy,products,type ProductKind,type Product,type References} from "@/lib/staff-pharmacy";
import type {PageResult} from "@/lib/types";

type Editor = ComponentProps<typeof PharmacyEditor>["editor"];
export function PharmacyWorkspace({kind}: {kind:ProductKind}) {
  const user=useStaffProfile();
  const t=useStaffText();
  if (!user.can_review_prescriptions) return kind==="medicine" ?
    <StaffCatalogueManager resource="medicines"/> : <p role="alert">{t("Pharmacy access required.","دسترسی دواخانه ضروری است.","د درملتون لاسرسی اړین دی.")}</p>;
  return <PharmacyList kind={kind}/>;
}

function PharmacyList({kind}: {kind:ProductKind}) {
  const t=useStaffText();
  const {locale}=useLocale();
  const labels=useLotLabels();
  const params=useSearchParams();
  const [editor,setEditor]=useState<Editor|undefined>(params.get("new")==="true"?{mode:"new"}:undefined);
  const [revision,refresh]=useState(0);
  const [search,setSearch]=useState(params.get("sku")||"");
  const [incomplete,setIncomplete]=useState(params.get("completion")==="true");
  const [page,setPage]=useState(1);
  const [notice,setNotice]=useState("");
  const query=new URLSearchParams({kind,search,page:String(page)});
  if (incomplete) query.set("completion","true");
  const list=useWorklist<PageResult<Product>>(products+"?"+query,revision);
  const refs=useWorklist<References>(pharmacy+"references/",revision);
  const medicine=kind==="medicine";
  const missing:Record<string,string>={
    photo:t("Exact photo","عکس دقیق","کره انځور"),
    unit:t("Selling unit","واحد فروش","د پلور واحد"),
    pack:t("Pack size","اندازه بسته","د بستې اندازه"),
    classification:t("Classification","طبقه‌بندی","ډلبندي"),
    stock:t("Eligible stock","موجودی قابل فروش","د پلور وړ زېرمه"),
    price:t("Price","قیمت","بیه"),
    description:t("Description","توضیحات","تشریح"),
    manufacturer:t("Manufacturer","تولیدکننده","جوړوونکی"),
    strength:t("Strength","قوت","قوت"),
    category:t("Category","دسته‌بندی","ډله")
  };
  useEffect(()=>{ document.getElementById("ops-content")?.focus(); window.scrollTo(0,0); },[editor,page]);
  function open(next: Editor) {
    setNotice("");
    setEditor(next);
  }
  function close() {
    setEditor(undefined);
    if (params.has("new")) history.replaceState(null,"",location.pathname);
  }
  const accessError=t("Check your clinical branch assignment and refresh.","صلاحیت کلینیکی شعبه را بررسی و صفحه را تازه کنید.","د څانګې مسلکي لاسرسی وګورئ او پاڼه تازه کړئ.");
  const refreshLabel=t("Refresh","تازه‌سازی","تازه کول");
  if (editor && refs.data) return <PharmacyEditor editor={editor} kind={kind} refs={refs.data} close={close} saved={row=>{
    setNotice(t("Saved","ثبت شد","ثبت شو")+" · "+row.brand_name+" · "+row.sku);
    close();
    setPage(1);
    refresh(value=>value+1);
  }}/>;
  return <section className="ops-page">
    <header className="ops-heading">
      <div><h1>{medicine?t("Medicines","دواها","درمل"):t("Other products","سایر محصولات","نور توکي")}</h1>
        <small>{t("Review the exact unit, price and current lots.","واحد دقیق، قیمت و بچ‌های فعلی را بررسی کنید.","کره واحد، بیه او اوسنۍ جوپې وګورئ.")}</small></div>
      <div className="ops-actions">
        <button className="ops-icon" title={refreshLabel} aria-label={refreshLabel} onClick={()=>refresh(value=>value+1)}><StaffIcon name="refresh"/></button>
        <button className="ops-btn primary" disabled={!refs.data} onClick={()=>open({mode:"new"})}>
          <StaffIcon name="plus"/>{medicine?t("Add medicine","افزودن دوا","درمل زیات کړئ"):t("Add product","افزودن محصول","توکی زیات کړئ")}
        </button>
      </div>
    </header>
    {notice && <p role="status">{notice}</p>}
    {(refs.failed||list.failed) && <p role="alert">{accessError}</p>}
    <section className="ops-box">
      <form className="ops-filters" onSubmit={event=>{
        event.preventDefault();
        setSearch(String(new FormData(event.currentTarget).get("search")||"").trim());
        setPage(1);
      }}>
        <label>{t("Name, manufacturer or SKU","نام، تولیدکننده یا کد","نوم، جوړوونکی یا کوډ")}<input name="search" maxLength={120} type="search" dir="auto" defaultValue={search}/></label>
        <button className="ops-btn"><StaffIcon name="search"/>{t("Search","جستجو","لټون")}</button>
        <label className="inline"><input type="checkbox" checked={incomplete} onChange={event=>{setPage(1);setIncomplete(event.target.checked);}}/>
          {t("Needs completion","نیازمند تکمیل","نیمګړي توکي")}</label>
      </form>
      <header className="ops-heading">
        <h2>{t("Products","محصولات","توکي")} · {list.data?formatNumber(list.data.count,locale):"…"}</h2>
        <div className="ops-actions">
          <Link className="ops-link" href="/staff/catalogue">{t("Drafts & supplier records","پیش‌نویس‌ها و اسناد تأمین‌کننده","مسودې او د عرضه کوونکي اسناد")}</Link>
          <Link className="ops-link" href="/staff/clinical-safety">{t("Recall & pack review","فراخوان و بررسی بسته","بېرته غوښتنه او کتنه")}</Link>
          <Link className="ops-link" href="/staff/support">{t("Support inbox","پیام‌های پشتیبانی","د مرستې پیغامونه")}</Link>
        </div>
      </header>
      {list.data?.count===0 && <p>{t("No matching products.","محصولی یافت نشد.","توکی ونه موندل شو.")}</p>}
      {list.data?.results.map(product=><article key={product.id} className="ops-pack">
        <div className="ops-row">
          <PackPhoto product={product}/>
          <div className="ops-pack-title">
            <h3><bdi>{product.brand_name} · {product.strength} · {product.pack_size}</bdi></h3>
            <small><bdi>{product.sku} · {product.manufacturer_name} · {product.dosage_form_name} · {product.selling_unit}</bdi></small>
            <span className="ops-tag">{product.classification==="unverified"?t("Awaiting review","منتظر بررسی","کتنې ته منتظر"):
              product.classification==="prescription"?t("Prescription required","نیازمند نسخه","نسخه اړینه ده"):t("Non-prescription","بدون نسخه","بې نسخې")}</span>
            {product.status!=="ACTIVE" && <span className="ops-tag">{product.status==="RECALLED"?t("Recalled","فراخوان شده","بېرته غوښتل شوی"):t("Off sale","توقف فروش","پلور بند دی")}</span>}
          </div>
          <div>
            <strong><bdi>{product.selling_price?formatMoney(product.selling_price,locale):"—"}</bdi></strong>
            <small>{t("Eligible units","تعداد قابل فروش","د پلور وړ شمېر")} · {formatNumber(product.available_quantity,locale)}</small>
            {product.pharmacy_in_stock && <small>{t("Pharmacy reports stock","موجود به گزارش دواخانه","د درملتون له مخې شته")}</small>}
          </div>
          {product.status!=="RECALLED" && <div className="ops-actions">
            <Link className="ops-link" href={"/staff/catalogue?sku="+encodeURIComponent(product.sku)}>{t("Catalogue","فهرست","لړلیک")}</Link>
            <button className="ops-btn" disabled={!refs.data} onClick={()=>open({mode:"edit",product})}>{t("Edit","ویرایش","سمون")}</button>
            <button className="ops-btn primary" disabled={!refs.data} onClick={()=>open({mode:"stock",product})}>{t("Add stock","افزودن موجودی","زېرمه زیاته کړئ")}</button>
          </div>}
        </div>
        {!!product.completion.length && <small>{t("Missing","ناتکمیل","نیمګړي")} · {product.completion.map(key=>missing[key]||key).join(" · ")}</small>}
        {!!product.batches.length && <details>
          <summary>{t("Lots, private costs & safety","بچ‌ها، قیمت خرید و مصونیت","جوپې، د پېر بیې او خوندیتوب")} · {formatNumber(product.batches.length,locale)}</summary>
          {product.batches.map(lot=><div className="ops-row" key={lot.id}>
            <div><bdi>{lot.batch_number} · {lot.expiry_date}</bdi>
              <small>{labels[lot.quality_status]} · {formatNumber(lot.available_quantity,locale)} · {refs.data?.locations.find(loc=>loc.id===lot.storage_location_id)?.name}</small>
              <small>{t("Cost","خرید","پېر")} · {formatMoney(lot.purchase_price,locale)} · {t("Sale","فروش","پلور")} · {formatMoney(lot.selling_price,locale)}</small>
            </div>
            {lot.recalled && <span className="ops-tag">{labels.RECALL}</span>}
            {lot.expired && <span className="ops-tag">{t("Expired","منقضی","پای ته رسېدلی")}</span>}
            {lot.historical && <span className="ops-tag">{t("History only","فقط سابقه","یوازې مخینه")}</span>}
            {batchActions(product,lot).length>0 && <button className="ops-btn" disabled={!refs.data} onClick={()=>open({mode:"batch",product,lot})}>{t("Lot action","اقدام روی بچ","د جوپې کړنه")}</button>}
          </div>)}
        </details>}
      </article>)}
      <Pages result={list.data} page={page} change={setPage}/>
    </section>
  </section>;
}
