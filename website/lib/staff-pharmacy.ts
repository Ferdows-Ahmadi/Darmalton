export const pharmacy = "staff/pharmacy/";
export const products = pharmacy + "products/";
export type ProductKind = "medicine" | "other";
export type Classification = "unverified" | "prescription" | "non_prescription";
export type Reference = { id: string; name: string; branch_id?: string };
export type References = Record<"branches"|"locations"|"suppliers"|"manufacturers"|"categories"|"dosage_forms",Reference[]>;
export type Lot = {
  id:string; batch_number:string; branch_id:string; storage_location_id:string;
  expiry_date:string; available_quantity:number; purchase_price:string; selling_price:string;
  quality_status:string; expired:boolean; historical:boolean; recalled:boolean; is_active:boolean;
};
export type Product = {
  id:string; sku:string; kind:ProductKind; version:string; brand_name:string; brand_name_dari:string;
  generic_name:string; strength:string; pack_size:string; selling_unit:string; country_of_manufacture:string;
  manufacturer_id:string; manufacturer_name:string; dosage_form_id:string; dosage_form_name:string;
  category_id:string; category_name:string; description:string; storage_instructions:string;
  status:string; classification:Classification; pharmacy_in_stock:boolean;
  selling_price:string|null; available_quantity:number; completion:string[];
  photo_url:string|null; photo_kind:string; batches:Lot[];
};

function value(form: FormData, name:string) {
  const raw = form.get(name);
  return typeof raw === "string" ? raw.trim() : "";
}
function fields(form: FormData, keys:string[]) {
  return Object.fromEntries(keys.map(key => [key,value(form,key)]));
}
export function receipt(form: FormData, product?: Product) {
  const supplier = value(form,"supplier_id");
  const location = value(form,"storage_location_id");
  return {
    ...(value(form,"manufactured") ? {manufactured:value(form,"manufactured")} : {}),
    ...fields(form,["purchase_price","selling_price","batch_number","expiry_date","quality_status","inspection_notes","invoice_number"]),
    quantity:Number(value(form,"quantity")),
    ...(product ? {version:product.version, ...(!product.selling_unit && {selling_unit:value(form,"selling_unit")})} : {}),
    ...(supplier === "new" ? {supplier:{
      ...fields(form,["company_name","contact_name","primary_phone","address","pharmacy_license_number","pharmacy_license_expires_on"]),
      verified:form.has("verified")
    }} : {supplier_id:supplier}),
    ...(location === "new" ? {location:fields(form,["branch_id","warehouse_name","rack","shelf"])} : {storage_location_id:location})
  };
}

const productKeys = ["brand_name","brand_name_dari","generic_name","country_of_manufacture","strength","pack_size",
  "selling_unit","description","storage_instructions","selling_price","status"] as const;
export function productPayload(form:FormData, kind: ProductKind, product?: Product) {
  const payload: Record<string, unknown> = product ? {version:product.version} : {kind};
  for (const key of productKeys) {
    if (form.has(key) && (!product || (product[key] ?? "") !== value(form,key))) payload[key] = value(form,key);
  }
  for (const key of ["manufacturer","dosage_form","category"] as const) {
    if (!form.has(key+"_id")) continue;
    const id = value(form,key+"_id");
    if (id === "new") payload[key+"_name"] = value(form,key+"_name");
    else if (product?.[(key+"_id") as "manufacturer_id" | "dosage_form_id" | "category_id"] !== id) payload[key+"_id"] = id;
  }
  const classification = value(form,"classification");
  const evidence = value(form,"evidence");
  if (!product || product.classification !== classification || evidence) {
    payload.classification = classification;
    payload.evidence = evidence;
  }
  if (!product && form.has("quantity")) payload.stock = receipt(form);
  if (form.has("photo_confirmed")) payload.photo_confirmed = true;
  return payload;
}

export function batchActions(product:Product, lot: Lot) {
  if (lot.historical) return [];
  const actions: string[] = [];
  if (!lot.recalled) actions.push("RECALL");
  if (lot.available_quantity > 0) actions.push(lot.expired ? "EXPIRY" : "DAMAGE");
  if (lot.recalled || lot.quality_status === "REJECTED" || lot.expired) return actions;
  if (lot.available_quantity > 0) actions.push("PRICES");
  if (lot.quality_status !== "APPROVED" && lot.available_quantity > 0 && product.status === "ACTIVE" &&
      product.selling_unit && product.classification !== "unverified" && product.manufacturer_id && product.pack_size &&
      (product.kind === "other" || product.strength)) actions.push("APPROVE");
  if (lot.quality_status !== "QUARANTINED") actions.push("QUARANTINE");
  actions.push("REJECT");
  return actions;
}
export function batchPayload(form:FormData, product:Product, lot:Lot, action:string) {
  if (!batchActions(product,lot).includes(action)) throw Error("Unavailable lot action");
  const base = {version:product.version, batch_id:lot.id, notes:value(form,"notes")};
  if (action === "PRICES") return {...base,...fields(form,["purchase_price","selling_price"])};
  return { ...base, action,
    ...(action === "RECALL" && {reference:value(form,"reference")}),
    ...(["EXPIRY","DAMAGE"].includes(action) && {quantity:Number(value(form,"quantity"))})
  };
}
export function minimumExpiry(now = new Date()) {
  return new Intl.DateTimeFormat("sv-SE", {timeZone:"Asia/Kabul", year:"numeric", month:"2-digit", day:"2-digit"})
    .format(new Date(now.getTime()+86400000));
}
