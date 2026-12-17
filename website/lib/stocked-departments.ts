import { publicApi } from "./server-api";
import { shopperCategories } from "./storefront";
export async function stockedDepartments() {
 const results=await Promise.all(shopperCategories.map(async c=> {
  const p=await publicApi<{count:number}>(`medicines/?shopper_category=${c.slug}&family_listing=true&include_variants=false&page_size=1`).catch(()=>null);
  return p && p.count>0 ? c : null;
 }));
 return results.filter(c=>c!==null);
}
