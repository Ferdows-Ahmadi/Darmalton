"use client";
import {useState, type ReactNode} from "react";
import {kabulDate} from "@/lib/staff-finance";
import {minimumExpiry, type Reference, type References, type Product} from "@/lib/staff-pharmacy";
import {useStaffText} from "./worklist";

export function ReferencePicker({name, label, options, current, children}:{
  name:string; label:string; options:Reference[]; current?:string; children?:ReactNode;
}) {
  const t=useStaffText();
  const initial = current && options.some(item=>item.id===current) ? current : "";
  const [selection,setSelection]=useState(initial);
  return <>
    <label>{label} *
      <select required name={name+"_id"} value={selection} onChange={event=>setSelection(event.target.value)}>
        <option value="">{t("Select","انتخاب کنید","وټاکئ")}</option>
        {options.map(option=><option key={option.id} value={option.id}>{option.name}</option>)}
        <option value="new">{t("+ Add new","+ ثبت مورد جدید","+ نوی ثبت")}</option>
      </select>
    </label>
    {selection==="new" && (children || <label>{t("New","جدید","نوی")} · {label} *
      <input name={name+"_name"} required maxLength={name==="category"?120:name==="dosage_form"?80:180}/>
    </label>)}
  </>;
}

export function PriceField({purchase, initial}:{purchase?:boolean; initial?:string|null}) {
  const t=useStaffText();
  return <label>{purchase ? t("Private purchase cost per unit","قیمت خرید فی واحد · داخلی","د واحد د پېر بیه · محرم"):
    t("Customer price per unit","قیمت فروش فی واحد","پلور بیه فی واحد")} · AFN *
    <input name={purchase?"purchase_price":"selling_price"} type="number" inputMode="decimal" min="0.01"
      step="0.01" max="999999999999.99" required defaultValue={initial || ""} dir="ltr"/>
  </label>;
}

export function StockFields({refs, product, canApprove}: {refs:References; product?:Product; canApprove:boolean}) {
  const t=useStaffText();
  const locations=refs.locations.map(loc=>({...loc, name:[refs.branches.find(branch=>branch.id===loc.branch_id)?.name,loc.name].filter(Boolean).join(" / ")}));
  return <section className="ops-box">
    <h2>{t("New stock receipt","ثبت موجودی جدید","د نوې زېرمې ثبت")}</h2>
    <div className="ops-fields">
      {product && !product.selling_unit && <label>{t("Exact unit sold","واحد دقیق فروش","د پلور کره واحد")} *<input name="selling_unit" maxLength={100} required/></label>}
      <label>{t("Quantity received","تعداد دریافت شده","ترلاسه شوی شمېر")} *<input name="quantity" type="number" min={1} step={1} max={2147483647} required/></label>
      <label>{t("New batch / lot number","شماره بچ جدید","د نوې جوپې شمېره")} *<input name="batch_number" maxLength={100} required dir="ltr"/></label>
      <label>{t("Manufacturing date","تاریخ تولید","د تولید نېټه")}<input name="manufactured" type="date"/></label>
      <label>{t("Expiry date","تاریخ انقضا","د پای نېټه")} *<input name="expiry_date" type="date" min={minimumExpiry()} required/></label>
      <PriceField purchase/>
      {product && <PriceField initial={product.selling_price}/>}
      <ReferencePicker name="supplier" label={t("Verified supplier","تأمین‌کننده معتبر","تایید شوی عرضه کوونکی")} options={refs.suppliers}>
        <div className="ops-fields wide">
          <label>{t("Company","شرکت","شرکت")} *<input name="company_name" maxLength={200} required/></label>
          <label>{t("Contact name","نام مسئول","د مسؤول نوم")} *<input name="contact_name" maxLength={160} required/></label>
          <label>{t("Phone","تلفن","تلیفون")} *<input type="tel" name="primary_phone" maxLength={32} required/></label>
          <label>{t("Address","آدرس","پته")} *<input name="address" maxLength={500} required/></label>
          <label>{t("Pharmacy licence no.","شماره جواز دواخانه","د درملتون جواز شمېره")} *<input name="pharmacy_license_number" maxLength={100} required/></label>
          <label>{t("Licence expiry","تاریخ انقضای جواز","د جواز پای نېټه")} *<input name="pharmacy_license_expires_on" type="date" min={kabulDate()} required/></label>
          <label className="inline wide"><input name="verified" type="checkbox" required/>{t("I verified the current licence","جواز فعلی را بررسی کردم","ما اوسنی جواز تایید کړ")}</label>
        </div>
      </ReferencePicker>
      <ReferencePicker name="storage_location" label={t("Storage location","محل نگهداری","د ساتلو ځای")} options={locations}>
        <div className="ops-fields wide">
          <label>{t("Branch","شعبه","څانګه")} *<select name="branch_id" defaultValue="" required>
            <option value="">{t("Select","انتخاب کنید","وټاکئ")}</option>
            {refs.branches.map(branch=><option key={branch.id} value={branch.id}>{branch.name}</option>)}</select></label>
          <label>{t("Store room","نام انبار","ګودام")} *<input name="warehouse_name" maxLength={160} required/></label>
          <label>{t("Rack","قفسه","المارۍ")} *<input name="rack" maxLength={40} required/></label>
          <label>{t("Shelf","طبقه","طاقچه")} *<input name="shelf" maxLength={40} required/></label>
        </div>
      </ReferencePicker>
      <label>{t("Invoice number","شماره بل","د بل شمېره")}<input name="invoice_number" maxLength={100}/></label>
      <label>{t("Inspection decision","نتیجه بررسی","د کتنې پایله")} *<select key={String(canApprove)} name="quality_status" defaultValue="PENDING" required>
        <option value="PENDING">{t("Pending inspection","منتظر بررسی","کتنې ته منتظر")}</option>
        <option value="QUARANTINED">{t("Quarantined","قرنطین","قرنطین")}</option>
        {canApprove && <option value="APPROVED">{t("Inspected and approved","بررسی و تأیید شد","وکتل او تایید شول")}</option>}
      </select></label>
      <label className="wide">{t("Inspection notes","یادداشت بررسی","د کتنې یادښتونه")} *<input name="inspection_notes" maxLength={460} required/></label>
    </div>
    {!canApprove && <p>{t("Confirm the pack and classification on an active product before release.","پیش از عرضه، بسته و طبقه‌بندی محصول فعال را تأیید کنید.","له پلور مخکې د فعال توکي بسته او ډلبندي تایید کړئ.")}</p>}
  </section>;
}
