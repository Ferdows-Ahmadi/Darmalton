"use client";

import { useState, useRef, type FormEvent } from "react";
import { apiFetch } from "@/lib/api";
import { useStaffText } from "./worklist";
import { endpoint, labels, Photo, failure, type Choices, type Detail, type T } from "./UnifiedCommon";
import css from "./Unified.module.css";

function types(t: T) {
  return {
    medicine: t("Medicine", "دوا", "درمل"),
    equipment: t("Medical equipment", "تجهیزات طبی", "طبي تجهیزات"),
    supplies: t("Medical supplies", "لوازم طبی", "طبي توکي"),
    supplement: t("Vitamins & supplements", "ویتامین و مکمل", "ویټامین او مکمل"),
    care: t("Personal care", "مراقبت شخصی", "شخصي پاملرنه"),
    baby: t("Baby care", "مراقبت کودک", "د ماشوم پاملرنه"),
    other: t("Other product", "محصول دیگر", "نور توکي"),
  };
}

export function Supplier({ item }: { item: Detail }) {
  const t = useStaffText(),
    l = labels(t),
    s = item.source;
  if (!s) return null;
  const columns: Record<string, string> = {
    A: t("Supplier reference", "مرجع تأمین‌کننده", "د عرضه کوونکي حواله"),
    B: l.name,
    C: l.generic_name,
    D: t("Dari name", "نام دری", "دري نوم"),
    E: l.strength,
    F: l.dosage_form,
    G: l.category,
    H: l.manufacturer,
    I: l.country_of_manufacture,
    J: l.pack_size,
    K: t(
      "Supplier note about prescription",
      "یادداشت نسخه تأمین‌کننده",
      "د نسخې په اړه د عرضه کوونکي یادښت",
    ),
    L: l.selling_price,
    M: l.selling_unit,
    N: l.barcode,
    O: l.description,
    P: l.storage_instructions,
    Q: t("Status", "وضعیت", "حالت"),
  };
  const flags: Record<string, string> = {
    "POSSIBLE DUPLICATE": t("Check for a matching item", "محصول مشابه را بررسی کنید", "ورته توکی وګورئ"),
    "PRICE CONFLICT": t("Review the price", "قیمت نیاز به بررسی دارد", "بیه وګورئ"),
    "IMAGE MISSING": t("Photo needed", "عکس موجود نیست", "انځور نشته"),
    "IMAGE CONFLICT": t("Photo mismatch", "تصویر با محصول مطابقت ندارد", "انځور سم نه دی"),
    "SHARED BARCODE": t("Shared barcode", "بارکد مشترک", "ګډ بارکوډ"),
    "PHARMACIST REVIEW REQUIRED": t(
      "Needs pharmacist review",
      "نیاز به بررسی فارمسست",
      "د فارمسست ارزونې ته اړتیا لري",
    ),
    "PACK INFORMATION INCOMPLETE": t(
      "Incomplete pack details",
      "معلومات بسته ناقص است",
      "د بستې معلومات نیمګړي دي",
    ),
    "BARCODE MISSING": t("Barcode not recorded", "بارکد ثبت نشده", "بارکوډ نشته"),
    "CONFIRMED NEW PRODUCT": t("Identified item", "محصول شناسایی شد", "توکی وپېژندل شو"),
    "CONFIRMED EXISTING PRODUCT": t(
      "Matched to existing item",
      "محصول موجود شناسایی شد",
      "له شته توکي سره برابر شو",
    ),
  };
  const references = [...new Set([s.photo, ...s.comparisons].filter((id): id is string => Boolean(id)))];
  return (
    <section className={css.section}>
      <h3>
        {t("Supplier information", "معلومات تأمین‌کننده", "د عرضه کوونکي معلومات")} · {s.row}
      </h3>
      <p>
        {s.flags
          .map((k) => flags[k])
          .filter(Boolean)
          .join(" · ")}
      </p>
      <dl className={css.facts}>
        {Object.entries(s.origin)
          .filter(([k, v]) => k in columns && v !== null && v !== "")
          .map(([k, v]) => (
            <div key={k}>
              <dt>{columns[k]}</dt>
              <dd>
                <bdi>{flags[String(v)] || v}</bdi>
              </dd>
            </div>
          ))}
      </dl>
      {s.question && <p dir="auto">{s.question}</p>}
      {s.batch_sale && (
        <p>
          {t("Batch price", "قیمت بچ", "د بستې بیه")} · {s.batch_sale}
        </p>
      )}
      {!!references.length && (
        <>
          <small>{t("For comparison only", "تنها برای مقایسه", "یوازې د پرتله کولو لپاره")}</small>
          <div className={css.actions}>
            {references.map((id) => (
              <a
                key={id}
                href={"/api/backend/staff/products?photo=" + encodeURIComponent(id)}
                target="_blank"
                rel="noopener noreferrer"
                aria-label={l.photos}
              >
                <Photo large refId={id} />
              </a>
            ))}
          </div>
        </>
      )}
    </section>
  );
}

type Props = {
  item?: Detail;
  choices: Choices;
  branch: string;
  done: (id: string, query: string) => void;
  close: () => void;
  busy: boolean;
  setBusy: (v: boolean) => void;
};
export function UnifiedForm({ item, choices, branch, done, close, busy, setBusy }: Props) {
  const t = useStaffText(),
    l = labels(t),
    f = item?.fields ?? {},
    clinical = choices.branches.length > 0;
  const [type, changeType] = useState(item?.type || "medicine");
  const [unit, setUnit] = useState(f.selling_unit || "");
  const [verify, confirm] = useState(false);
  const [error, fail] = useState("");
  const [qty, changeQty] = useState("");
  const lock = useRef(false),
    key = useRef<string>("");
  const medicine = ["medicine", "supplement"].includes(type);
  const unitName = unit || l.selling_unit;
  const unitOptions = [
    t("Tablet", "تابلیت", "ګولۍ"),
    t("Capsule", "کپسول", "کپسول"),
    t("Strip", "ورق", "پاڼه"),
    t("Box", "جعبه", "بکس"),
    t("Bottle", "بوتل", "بوتل"),
    t("Tube", "تیوب", "ټیوب"),
    t("Piece", "دانه", "دانه"),
    t("Pack", "بسته", "بسته"),
  ];
  const input = (name: string, title = l[name], values?: string[], required = false) => (
    <label>
      {title}
      <input
        type="text"
        dir="auto"
        name={name}
        required={required}
        list={values ? name + "-values" : undefined}
        defaultValue={f[name] || ""}
        maxLength={name === "barcode" ? 64 : 180}
        placeholder={
          values
            ? t("Choose or type a new name", "انتخاب یا نام جدید را تایپ کنید", "وټاکئ یا نوی نوم ولیکئ")
            : undefined
        }
      />
      {values && (
        <datalist id={name + "-values"}>
          {values.map((label) => (
            <option key={label} value={label} />
          ))}
        </datalist>
      )}
    </label>
  );
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (lock.current) return;
    const form = new FormData(event.currentTarget);
    lock.current = true;
    setBusy(true);
    fail("");
    try {
      key.current ||= crypto.randomUUID();
      const fields: Record<string, string> = {};
      for (const [k, v] of form.entries())
        if (
          typeof v === "string" &&
          ![
            "branch",
            "product_type",
            "classification",
            "evidence",
            "verify",
            "quantity",
            "batch_number",
            "expiry_date",
          ].includes(k)
        )
          fields[k] = v.trim();
      const payload = {
        key: key.current,
        signature: item?.signature,
        fields,
        product_type: type,
        branch: branch || null,
        quantity: Number(qty || 0),
        batch_number: form.get("batch_number") || "",
        expiry_date: form.get("expiry_date") || null,
        classification: medicine ? form.get("classification") : "non_prescription",
        verify,
        evidence: form.get("evidence") || "",
      };
      const body = new FormData();
      body.append("payload", JSON.stringify(payload));
      for (const file of form.getAll("photo"))
        if (file instanceof File && file.size > 0) body.append("photo", file);
      const saved = await apiFetch<{ id: string }>(endpoint + (item ? item.id + "/" : ""), {
        method: "POST",
        body,
      });
      done(saved.id, fields.brand_name);
    } catch (e) {
      fail(failure(e, t));
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  return (
    <form onSubmit={save} className={css.form}>
      <div className={css.inner}>
        <section className={css.fields}>
          <label>
            {t("Product type", "نوع محصول", "د توکي ډول")}
            <select
              name="product_type"
              value={type}
              onChange={(e) => changeType(e.target.value)}
              disabled={item?.active}
            >
              {Object.entries(types(t)).map(([k, v]) => (
                <option key={k} value={k}>
                  {v}
                </option>
              ))}
            </select>
          </label>
          {input("brand_name", l.name, undefined, true)}
          {input("category", l.category, choices.category, verify)}
          {input("manufacturer", l.manufacturer, choices.manufacturer, verify || Number(qty) > 0)}
          {medicine
            ? input("strength", l.strength, undefined, verify)
            : input("strength", t("Specification", "مشخصات", "ځانګړتیا"))}
          <label>
            {l.selling_unit}
            <input
              name="selling_unit"
              list="selling-units"
              dir="auto"
              maxLength={100}
              value={unit}
              required={verify || Number(qty) > 0}
              onChange={(e) => setUnit(e.target.value)}
              readOnly={Boolean(item?.active && f.selling_unit)}
            />
            <datalist id="selling-units">
              {unitOptions.map((v) => (
                <option value={v} key={v} />
              ))}
            </datalist>
          </label>
          {medicine &&
            input("dosage_form", l.dosage_form, choices.dosage_form, verify || Number(qty) > 0)}
          {input("pack_size", l.pack_size, undefined, verify || Number(qty) > 0)}
          <label className={!medicine ? css.full : undefined}>
            {l.description}
            <textarea
              dir="auto"
              rows={2}
              maxLength={4000}
              name="description"
              defaultValue={f.description || ""}
            />
          </label>
          <label className={css.upload}>
            {l.photos}
            <span className={css.actions}>
              <Photo refId={item?.photos[0]} />
              <input
                name="photo"
                type="file"
                accept="image/jpeg,image/png,image/webp"
                multiple
                required={verify && choices.require_photo && !item?.photos.length}
              />
            </span>
          </label>
          {clinical && (
            <label>
              {l.purchase_cost} · AFN / {unitName}
              <input
                type="number"
                min="0.01"
                step="0.01"
                name="purchase_cost"
                defaultValue={f.purchase_cost || ""}
                placeholder={item?.purchase_price || ""}
                required={Number(qty) > 0}
              />
            </label>
          )}
          <label>
            {l.selling_price} · AFN / {unitName}
            <input
              type="number"
              min="0.01"
              step="0.01"
              name="selling_price"
              defaultValue={f.selling_price || ""}
              required={verify}
            />
          </label>
          {clinical && !item && (
            <>
              <label>
                {l.quantity} · {unitName}
                <input
                  type="number"
                  name="quantity"
                  min={0}
                  max={1000000}
                  value={qty}
                  placeholder="0"
                  onChange={(e) => changeQty(e.target.value)}
                />
              </label>
              <label>
                {l.expiry}
                <input type="date" name="expiry_date" disabled={!Number(qty)} />
              </label>
              {Number(qty) > 0 && (
                <>
                  <label>
                    {l.batch}
                    <input name="batch_number" dir="auto" maxLength={100} />
                  </label>
                  <p className={css.note}>
                    {t(
                      "Stock is recorded as a paid purchase. Packs without verification stay on hold.",
                      "موجودی به‌صورت خرید پرداخت‌شده ثبت می‌شود. بسته‌های تأییدنشده قابل فروش نیستند.",
                      "زېرمه د ورکړل شوي پېر په توګه ثبتېږي. ناتایید شوې بسته نه پلورل کېږي.",
                    )}
                  </p>
                </>
              )}
            </>
          )}
          {medicine && (
            <label>
              {l.classification}
              <select
                name="classification"
                defaultValue={f.requested_rx || item?.classification || "unverified"}
                required={verify}
              >
                <option value="unverified" disabled={verify}>
                  {t("Not verified", "تأیید نشده", "نه دی تایید شوی")}
                </option>
                <option value="prescription">
                  {t("Prescription required", "با نسخه", "نسخه غواړي")}
                </option>
                <option value="non_prescription">{t("No prescription", "بدون نسخه", "بې نسخه")}</option>
              </select>
            </label>
          )}
          {item?.source?.needs_resolution && input("resolution", l.resolution, undefined, verify)}
        </section>
        {clinical && (
          <div className={css.verify}>
            <label className="inline">
              <input
                type="checkbox"
                name="verify"
                checked={verify}
                onChange={(e) => confirm(e.target.checked)}
              />
              {t(
                "I verified the exact pack, price, photo rights and dispensing status. List this product.",
                "بسته، قیمت، حق استفاده از تصویر و شرایط عرضه را تأیید کردم. محصول در فهرست عمومی نمایش داده شود.",
                "بسته، بیه، د انځور حق او د ورکړې حالت مې تایید کړل. توکی په عام نوملړ کې وښایئ.",
              )}
            </label>
            {verify && (
              <label>
                {t(
                  "Source for the dispensing decision",
                  "مرجع تأیید شرایط عرضه",
                  "د ورکړې د تایید سرچینه",
                )}
                <input name="evidence" required maxLength={300} />
              </label>
            )}
          </div>
        )}
        {!clinical && (
          <p>
            {t(
              "A pharmacist must verify the product before dispensing. Stock and costs require a branch assignment.",
              "تأیید فارمسست برای عرضه و تعیین شعبه برای دسترسی به موجودی و هزینه ضروری است.",
              "د پلور لپاره د فارمسست تایید او د زېرمې لپاره د څانګې ټاکنه اړینه ده.",
            )}
          </p>
        )}
        <details className={css.more}>
          <summary>{t("More information", "معلومات بیشتر", "نور معلومات")}</summary>
          <div className={css.fields}>
            {input("barcode")}
            {medicine && input("generic_name")}
            {input("country_of_manufacture")}
            {input("storage_instructions")}
            {input("brand_name_dari", t("Dari name", "نام دری", "دري نوم"))}
            {input("brand_name_pashto", t("Pashto name", "نام پشتو", "پښتو نوم"))}
            {input("description_dari", t("Dari description", "توضیحات دری", "دري تشریح"))}
            {input("description_pashto", t("Pashto description", "توضیحات پشتو", "پښتو تشریح"))}
          </div>
          {item && <Supplier item={item} />}
        </details>
      </div>
      <footer className={css.footer}>
        {error && <span role="alert">{error}</span>}
        <button className="ops-btn" type="button" onClick={close} disabled={busy}>
          {l.cancel}
        </button>
        <button className="ops-btn primary" type="submit" disabled={busy}>
          {busy ? l.loading : l.save}
        </button>
      </footer>
    </form>
  );
}
