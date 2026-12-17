export type CatalogueFields = Record<string,string>;
export type CatalogueSource = {
  row:number|null; scope:"new"|"existing"; flags:string[]; linked_at_import:boolean;
  label:string; question:string; origin:CatalogueFields; sale:string; batch_sale:string;
  confirmed:string|null; comparison:string[];
};
export type CatalogueRow = {
  id:string; sku:string; revision:number; fields:CatalogueFields; photos:string[];
  missing:string[]; duplicates:string[]; pending:boolean; archived:boolean; rejected:boolean;
  linked:boolean; status:string; approved_price:string; source:CatalogueSource|null;
};
export type CataloguePicture = {
  reference:string; title:string; observations:string; related:string[]; proposal_id:string|null;
};
export type PrivateCatalogue = {
  clinical:boolean; historical:boolean; records:CatalogueRow[]; photos:CataloguePicture[];
  choices:Record<string,string[]>;
};
export type CatalogueLog = {history:{action:string; date:string; notes:string; reviewer:string}[]};
export type CataloguePreview = {digest:string; applied:boolean; changes:{sku:string;kind:string;fields:string[]}[]};
export type CatalogueMatch = {sku:string; id:string; revision:number};

export const catalogueFilters: Record<string,(r:CatalogueRow)=>boolean> = {
  all:r=>!r.archived,
  drafted:r=>!r.archived && !!r.source?.linked_at_import,
  held:r=>!r.archived && r.source?.scope==="new" && !r.source.linked_at_import,
  live:r=>!r.archived && r.status==="ACTIVE",
  review:r=>!r.archived && r.pending,
  rejected:r=>!r.archived && r.rejected,
  incomplete:r=>!r.archived && !!r.missing.length,
  photos:r=>!r.archived && !r.photos.length,
  prices:r=>!r.archived && (!Number(r.fields.selling_price) || !!r.source?.flags.includes("PRICE CONFLICT")),
  duplicates:r=>!r.archived && (!!r.duplicates.length || !!r.source?.flags.some(f=>f==="POSSIBLE DUPLICATE"||f==="SHARED BARCODE")),
  archived:r=>r.archived,
};

export function matchesCatalogue(row:CatalogueRow, search:string) {
  const words = search.trim().toLowerCase().split(/\s+/);
  const text = [row.sku, ...Object.values(row.fields), ...Object.values(row.source?.origin || {})].join(" ").toLowerCase();
  return words.every(word=>text.includes(word));
}

export function availablePictures(row:CatalogueRow, photos:CataloguePicture[]) {
  return photos.filter(p=>p.reference===row.source?.confirmed || p.proposal_id===row.id);
}
