"use client";

import Image from "next/image";
import { useEffect, useState, type FormEvent } from "react";
import { useStaffText } from "./worklist";
import { StaffIcon } from "./StaffIcon";
import { PriceField, ReferencePicker, StockFields } from "./PharmacyFields";
import { ApiError, apiFetch } from "@/lib/api";
import { proxiedAssetUrl } from "@/lib/normalize-backend-payload";
import { validateCatalogueImage } from "@/lib/staff-catalogue";
import { batchActions, batchPayload, products, productPayload, receipt,
  type References, type Product, type ProductKind, type Lot } from "@/lib/staff-pharmacy";

type Editor = { mode:"new"|"edit"|"stock"|"batch"; product?:Product; lot?:Lot };

export function PackPhoto({product}: {product:Product}) {
  const url = product.photo_url && proxiedAssetUrl(product.photo_url);
  return url?.startsWith("/api/assets/") ? <Image src={url} alt={product.brand_name} width={64} height={64} unoptimized style={{objectFit:"contain"}}/> :
    <span className="ops-badge"><StaffIcon name="photo"/></span>;
}

function PhotoInput({product}:{product?:Product}) {
  const t = useStaffText();
  const [preview,setPreview] = useState("");
  useEffect(() => () => { if (preview) URL.revokeObjectURL(preview); },[preview]);
  return <div className="ops-fields wide">
    <label>{t("Exact pack photo","عکس بسته دقیق","د همدې بستې انځور")}
      <input name="photo" type="file" accept="image/png,image/webp,image/jpeg" onChange={event => {
        const input = event.currentTarget;
        const file = input.files?.[0] || null;
        const bad = validateCatalogueImage(file);
        input.setCustomValidity(bad ? t("Check file type and size","نوع و حجم عکس را بررسی کنید","د انځور ډول او حجم وګورئ") : "");
        input.reportValidity();
        setPreview(file && !bad ? URL.createObjectURL(file) : "");
      }}/>
      <small>JPEG / PNG / WebP · 128–6000 px · ≤ 5 MB</small>
    </label>
    {preview ? <>
      <Image src={preview} alt={t("Selected photo","عکس انتخابی","ټاکل شوی انځور")} unoptimized width={126} height={126} style={{objectFit:"contain"}}/>
      <label className="inline" key={preview}><input type="checkbox" name="photo_confirmed" required/>
        {t("I verified this photo matches this exact pack.","تطابق عکس با همین بسته را تأیید می‌کنم.","تاییدوم چې دا انځور د همدې بستې دی.")}</label>
    </> : product && <PackPhoto product={product}/>}
  </div>;
}

export function useLotLabels(): Record<string,string> {
  const t = useStaffText();
  return {
    PRICES:t("Change prices","تغییر قیمت‌ها","بیې بدلې کړئ"),
    APPROVE:t("Approve release","تأیید عرضه","پلور تایید کړئ"),
    REJECT:t("Reject lot","رد بچ","جوپه رد کړئ"),
    DAMAGE:t("Record damage","ثبت آسیب","زیان ثبت کړئ"),
    EXPIRY:t("Record expiry","ثبت انقضا","پای ثبت کړئ"),
    RECALL:t("Recall","فراخوان","بېرته غوښتنه"),
    QUARANTINE:t("Quarantine","قرنطین","قرنطین"),
    APPROVED:t("Approved","تأیید شده","تایید شوې"),
    REJECTED:t("Rejected","رد شده","رد شوې"),
    QUARANTINED:t("Quarantined","قرنطین شده","قرنطین شوې"),
    PENDING:t("Awaiting inspection","منتظر بررسی","کتنې ته منتظره")
  };
}

function BatchFields({product,lot,action,change}:{product:Product;lot:Lot;action:string;change:(action:string)=>void}) {
  const t = useStaffText();
  const labels=useLotLabels();
  return <section className="ops-box">
    <h2><bdi>{lot.batch_number}</bdi> · <bdi>{lot.expiry_date}</bdi></h2>
    <div className="ops-fields">
      <label>{t("Action","اقدام","کړنه")} *
        <select value={action} onChange={event=>change(event.target.value)} required>
          <option value="">{t("Select","انتخاب کنید","وټاکئ")}</option>
          {batchActions(product,lot).map(key=><option key={key} value={key}>{labels[key]}</option>)}
        </select>
      </label>
      {action==="PRICES" && <><PriceField purchase initial={lot.purchase_price}/><PriceField initial={lot.selling_price}/></>}
      {["DAMAGE","EXPIRY"].includes(action) && <label>{t("Affected units","تعداد متأثر","اغېزمن واحدونه")} *
        <input type="number" name="quantity" min={1} step={1} max={lot.available_quantity} required/></label>}
      {action==="RECALL" && <label>{t("Recall reference","سند فراخوان","د بېرته غوښتنې سند")} *
        <input name="reference" maxLength={100} required/></label>}
      <label className="wide">{t("Reason and evidence","دلیل و سند","لامل او سند")} *<textarea name="notes" required maxLength={460}/></label>
      {action && <label key={action} className="inline wide"><input type="checkbox" required/>{t("Confirm","تأیید","تایید")} · {labels[action]} · <bdi>{lot.batch_number}</bdi></label>}
    </div>
  </section>;
}

function ProductFields({kind,refs,product}: {kind:ProductKind;refs:References;product?:Product}) {
  const t=useStaffText();
  const medicine=kind==="medicine";
  const [stock,setStock]=useState(!product);
  const [status,setStatus]=useState(product?.status || "ACTIVE");
  const [classification,setClassification]=useState<string>(product?.classification || "");
  const [changed,setChanged]=useState(false);
  const locked=(product?.batches.length ?? 0)>0;
  const secured = (field?:string) => !!field && locked;
  return <>
    <section className="ops-box" onChange={event=>{
      if (!product) return;
      const fields = new FormData((event.target as HTMLInputElement).form!);
      const payload=productPayload(fields,kind,product);
      setChanged(["brand_name","brand_name_dari","generic_name","country_of_manufacture","pack_size","strength",
        "manufacturer_id","manufacturer_name","dosage_form_id","dosage_form_name"].some(key=>key in payload));
    }}>
      <h2>{t("Product & exact pack","محصول و بسته دقیق","توکی او کره بسته")}</h2>
      {locked && <p>{t("Use a separate product for a different pack.","برای بسته متفاوت محصول جداگانه ثبت کنید.","د بلې بستې لپاره جلا توکی ثبت کړئ.")}</p>}
      <div className="ops-fields">
        <label>{medicine?t("Medicine name","نام دوا","د درملو نوم"):t("Product name","نام محصول","د توکي نوم")} *
          <input name="brand_name" maxLength={180} required readOnly={secured(product?.brand_name)} defaultValue={product?.brand_name}/></label>
        <label>{t("Generic name","نام جنریک","جنریک نوم")}<input name="generic_name" maxLength={180} defaultValue={product?.generic_name}/></label>
        {secured(product?.manufacturer_id) ? <label>{t("Manufacturer","تولیدکننده","جوړوونکی")}<input readOnly value={product?.manufacturer_name}/></label> :
          <ReferencePicker name="manufacturer" label={t("Manufacturer","تولیدکننده","جوړوونکی")} options={refs.manufacturers} current={product?.manufacturer_id}/>}
        <ReferencePicker name="category" label={t("Category","دسته‌بندی","ډله")} options={refs.categories} current={product?.category_id}/>
        {secured(product?.dosage_form_id) ? <label>{t("Form","شکل","بڼه")}<input readOnly value={product?.dosage_form_name}/></label> :
          <ReferencePicker name="dosage_form" label={t("Dosage form / format","شکل دوا یا محصول","د درملو یا توکي بڼه")} options={refs.dosage_forms} current={product?.dosage_form_id}/>}
        <label>{t("Strength","قوت","قوت")}{medicine?" *":""}
          <input name="strength" maxLength={100} required={medicine} readOnly={secured(product?.strength)} defaultValue={product?.strength}/></label>
        <label>{t("Pack size","اندازه بسته","د بستې اندازه")} *<input name="pack_size" maxLength={100} required readOnly={secured(product?.pack_size)} defaultValue={product?.pack_size}/></label>
        <label>{t("Exact unit sold","واحد دقیق فروش","د پلور کره واحد")} *<input name="selling_unit" required maxLength={100} readOnly={!!product?.selling_unit} defaultValue={product?.selling_unit}/></label>
        <PriceField initial={product?.selling_price}/>
      </div>
      <details><summary>{t("Additional details & storage","جزئیات بیشتر و نگهداری","نور جزیات او ساتنه")}</summary>
        <div className="ops-fields">
          <label>{t("Dari name","نام دری","دري نوم")}<input name="brand_name_dari" maxLength={180} defaultValue={product?.brand_name_dari}/></label>
          <label>{t("Country of manufacture","کشور سازنده","جوړوونکی هېواد")}<input name="country_of_manufacture" maxLength={120} defaultValue={product?.country_of_manufacture}/></label>
          <label className="wide">{t("Verified description","توضیحات تأیید شده","تایید شوی بیان")}<textarea name="description" maxLength={4000} defaultValue={product?.description}/></label>
          <label className="wide">{t("Storage instructions","شرایط نگهداری","د ساتلو لارښوونې")}<textarea name="storage_instructions" maxLength={1500} defaultValue={product?.storage_instructions}/></label>
        </div>
      </details>
      <PhotoInput product={product}/>
    </section>
    <section className="ops-box">
      <h2>{t("Dispensing & listing","عرضه و فروش","ورکړه او پلور")}</h2>
      <div className="ops-fields">
        <label>{t("Dispensing classification","طبقه‌بندی عرضه","د ورکړې ډلبندي")} *
          <select name="classification" required value={classification} onChange={e=>setClassification(e.target.value)}>
            <option value="">{t("Select","انتخاب کنید","وټاکئ")}</option>
            <option value="unverified">{t("Awaiting review","منتظر بررسی","کتنې ته منتظر")}</option>
            <option value="prescription">{t("Prescription required","نیازمند نسخه","نسخه اړینه ده")}</option>
            <option value="non_prescription">{t("Non-prescription","بدون نسخه","بې نسخې")}</option>
          </select>
        </label>
        <label>{t("Listing","عرضه","پلور")} *<select name="status" value={status} onChange={e=>setStatus(e.target.value)} required>
          <option value="ACTIVE">{t("Active","فعال","فعال")}</option>
          <option value="INACTIVE">{t("Archive / stop sale","آرشیف و توقف فروش","ارشیف او د پلور بندول")}</option>
          {product?.status==="DRAFT" && <option value="DRAFT" disabled>{t("Draft","پیش‌نویس","مسوده")}</option>}
        </select></label>
        <label className="wide">{t("Classification evidence or reason for review","سند طبقه‌بندی یا دلیل بررسی","د ډلبندۍ سند یا د کتنې لامل")}{changed || product?.classification!==classification?" *":""}
          <input name="evidence" maxLength={300} required={changed || product?.classification!==classification}/></label>
      </div>
      {product && <small>{t("A list price change also updates eligible lots.","تغییر قیمت فروش شامل بچ‌های قابل فروش می‌شود.","د پلور د بیې بدلون پر ټولو د پلور وړ جوپو پلي کېږي.")}</small>}
      {!product && <label className="inline"><input type="checkbox" checked={stock} onChange={e=>setStock(e.target.checked)}/>
        {t("Register the first lot now","ثبت اولین بچ همزمان با محصول","لومړۍ جوپه اوس ثبت کړئ")}</label>}
    </section>
    {stock && <StockFields refs={refs} canApprove={status==="ACTIVE" && !!classification && classification!=="unverified"}/>}
  </>;
}

export function PharmacyEditor({editor,kind,refs,close,saved}: {
  editor:Editor; kind:ProductKind; refs:References; close:()=>void; saved:(product:Product)=>void;
}) {
  const {mode,product,lot}=editor;
  const t=useStaffText();
  const [action,setAction]=useState("");
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  const back=t("Cancel","انصراف","لغوه کول");
  const title=mode==="batch"?t("Lot action","اقدام روی بچ","د جوپې کړنه"):mode==="stock"?t("Add stock","افزودن موجودی","زېرمه زیاته کړئ"):
    product?t("Edit product","ویرایش محصول","توکی سم کړئ"):kind==="medicine"?t("Add medicine","افزودن دوا","درمل زیات کړئ"):t("Add product","افزودن محصول","توکی زیات کړئ");
  async function submit(event:FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form=event.currentTarget;
    const values=new FormData(form);
    setBusy(true);
    setError("");
    try {
      let path=products+(product?product.id+"/":"");
      let body: BodyInit;
      let method="POST";
      if (mode==="stock" && product) {
        path+="stock/";
        body=JSON.stringify(receipt(values,product));
      } else if (mode==="batch" && product && lot) {
        path+=action==="PRICES"?"prices/":"safety/";
        body=JSON.stringify(batchPayload(values,product,lot,action));
      } else {
        if(product) method="PATCH";
        const json=JSON.stringify(productPayload(values,kind,product));
        const photo=values.get("photo");
        if(photo instanceof File && photo.size>0) {
          const multi=new FormData();
          multi.set("payload",json);
          multi.set("photo",photo);
          body=multi;
        } else body=json;
      }
      const result=await apiFetch<Product>(path,{method,body});
      saved(result);
    } catch (failure) {
      const fields=failure instanceof ApiError?Object.keys(failure.fields):[];
      const invalid=fields.map(key=>form.elements.namedItem(key)).find(input=>input instanceof HTMLElement);
      if (invalid instanceof HTMLElement) {
        invalid.closest("details")?.setAttribute("open","");
        requestAnimationFrame(()=>invalid.focus());
      }
      if (failure instanceof ApiError && failure.status<500) {
        setError(fields.includes("version") ? t("The record changed. Reopen it before saving.","رکورد تغییر کرده، دوباره باز کنید.","ریکارډ بدل شوی، بیا یې پرانیزئ.") :
          t("Check the selected pack, required fields and branch access.","بسته، خانه‌های ضروری و صلاحیت شعبه را بررسی کنید.","بسته، اړین معلومات او د څانګې لاسرسی وګورئ.")+
          (fields.length ? " · "+fields.filter(field=>/^[a-z_]+$/.test(field)).join(", "):""));
      } else setError(t("Connection lost. Check the record before retrying.","ارتباط قطع شد. پیش از کوشش دوباره ثبت را بررسی کنید.","اړیکه پرې شوه. له بیا هڅې مخکې ثبت وګورئ."));
    } finally {setBusy(false);}
  }
  return <form className="ops-page" onSubmit={submit}>
    <header className="ops-heading"><div><h1>{title}</h1>
      {product && <p><bdi>{product.brand_name} · {product.strength} · {product.pack_size} · {product.sku}</bdi></p>}</div>
      <button className="ops-btn" type="button" disabled={busy} onClick={close}>{back}</button>
    </header>
    <fieldset className="ops-page" disabled={busy}>
      {mode==="batch" && product && lot ? <BatchFields product={product} lot={lot} action={action} change={setAction}/> :
        mode==="stock" && product ? <StockFields refs={refs} product={product} canApprove={product.status==="ACTIVE" && product.classification!=="unverified"}/> :
          <ProductFields kind={kind} refs={refs} product={product}/>}
    </fieldset>
    {error && <p role="alert">{error}</p>}
    <div className="ops-actions">
      <button type="submit" className="ops-btn primary" disabled={busy}><StaffIcon name="check"/>{busy?"…":t("Save","ذخیره","ثبت")}</button>
      <button type="button" className="ops-btn" disabled={busy} onClick={close}>{back}</button>
    </div>
  </form>;
}
