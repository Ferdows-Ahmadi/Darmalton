import type { Locale } from "@/lib/locale";
export function words(locale:Locale, en:string, fa:string, ps:string) { return locale==="en"?en:locale==="fa-AF"?fa:ps; }
export function artFor(slug:string) {
  if (/vitamin|supple|suppel|iron|tonic|diet|appiteite|brain/.test(slug)) return "vitamins";
  if (/blood|heart|calcium-channel/.test(slug)) return "heart";
  if (/baby/.test(slug)) return "baby";
  if (/device/.test(slug)) return "devices";
  if (slug==="pain-relief") return "pain";
  if (slug==="kidney-stones") return "kidney";
  if (/proton-pump|digest/.test(slug)) return "digestive";
  if (/skin|personal/.test(slug)) return "care";
  return "medicine";
}
export function groupDescription(slug:string,l:Locale) {
  const art=artFor(slug);
  if(art==="vitamins") return words(l,"Explore supplements and their pack sizes","مکمل‌ها و اندازهٔ بسته‌های موجود","بشپړوونکي او د بستو اندازې وګورئ");
  if(art==="heart") return words(l,"Medicines for heart and blood pressure care","دواهای مربوط به قلب و فشار خون","د زړه او وینې فشار لپاره درمل");
  if(art==="devices") return words(l,"Browse available health equipment","تجهیزات صحی موجود را ببینید","شته روغتیایي وسایل وګورئ");
  if(art==="baby") return words(l,"Products for babies and families","محصولات مراقبت از کودک و خانواده","د ماشوم او کورنۍ لپاره توکي");
  if(art==="pain") return words(l,"Browse pain relief products","محصولات تسکین درد را ببینید","د درد کمولو توکي وګورئ");
  if(art==="kidney") return words(l,"Products for kidney and urinary care","محصولات مراقبت از گرده و مجاری ادرار","د پښتورګو او ادراري پاملرنې توکي");
  if(art==="digestive") return words(l,"Products for digestive care","محصولات مراقبت از جهاز هاضمه","د هاضمې پاملرنې توکي");
  if(art==="care") return words(l,"Explore products in this care category","محصولات این بخش را ببینید","د پاملرنې د دې برخې توکي وګورئ");
  return words(l,"Compare medicines, strengths and packs","دواها، مقدارها و بسته‌ها را مقایسه کنید","درمل، قوتونه او بستې پرتله کړئ");
}

export function healthShortcut(slug:string,l:Locale,fallback:string){
 if(slug==="calcium-channel-blockers-ccbs")return words(l,"Heart health","صحت قلب","د زړه روغتیا");
 if(slug==="pain-relief")return words(l,"Pain relief","تسکین درد","د درد کمول");
 if(slug==="kidney-stones")return words(l,"Kidney health","صحت گرده","د پښتورګو روغتیا");
 return fallback;
}
