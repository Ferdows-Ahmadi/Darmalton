import Image from "next/image";
import Link from "next/link";
import {ProductSearch} from "../ProductSearch";
import {CareIcon} from "./CareIcon";
import {words} from "@/lib/design-copy";
import {textFor, type Locale} from "@/lib/locale";
export type CareShortcut={key:string;label:string;href:string;art:string};
export function CareHome({locale,groups}:{locale:Locale;groups:CareShortcut[]}){
 const w=(e:string,f:string,p:string)=>words(locale,e,f,p);
 const actions=[{href:"/prescriptions/upload",icon:"rx",label:textFor(locale,"rx")},{href:"/contact",icon:"support",label:w("Pharmacy support","تماس با دواخانه","له درملتون سره اړیکه")},{href:"/orders",icon:"orders",label:w("Track order","پیگیری سفارش","فرمایش تعقیبول")}] as const;
 return <div className="care-front">
 <section className="care-hero"><div><p>{w("YOUR DIGITAL PHARMACY","دواخانهٔ دیجیتال شما","ستاسو ډیجیټل درملتون")}</p><h1>{w("Care, closer","مراقبت صحی،","روغتیايي پاملرنه،")} <em>{w("to you.","نزدیک به شما.","تاسو ته نږدې.")}</em></h1>
 <span>{w("Find medicines, send a prescription and follow your order in one place.","دوا پیدا کنید، نسخه بفرستید و سفارش خود را همین‌جا پیگیری کنید.","درمل ومومئ، نسخه ولېږئ او خپل فرمایش دلته تعقیب کړئ.")}</span></div><Image alt="" src="/redesign/hero.webp" width={720} height={500} sizes="(max-width:767px) 46vw, 480px" priority fetchPriority="high"/></section>
 <div className="care-search"><ProductSearch/></div>
 <nav className="care-actions" aria-label={w("Pharmacy services","خدمات دواخانه","د درملتون خدمتونه")}>{actions.map(a=><Link key={a.href} href={a.href}><CareIcon name={a.icon} size={29}/><strong>{a.label}</strong></Link>)}</nav>
 {groups.length>0&&<section className="care-groups"><header><h2>{textFor(locale,"shopperCategories")}</h2><Link href="/categories">{w("View all","دیدن همه","ټول وګورئ")} <CareIcon name="right" size={15}/></Link></header><div>{groups.slice(0,4).map(g=><Link href={g.href} key={g.key}><span data-art={g.art}><Image src={`/redesign/category-${g.art}.webp`} alt="" width={96} height={96} sizes="80px"/></span><strong>{g.label}</strong></Link>)}</div></section>}
 <Link href="/categories" className="care-season"><Image src="/redesign/seasonal.webp" fill priority fetchPriority="high" sizes="(max-width:767px) 96vw, 1100px" alt=""/><span><strong>{w("Seasonal care","مراقبت‌های فصلی","موسمي پاملرنه")}</strong><small>{w("Explore everyday health essentials","محصولات مورد نیاز روزانه را ببینید","د ورځنۍ روغتیا توکي وګورئ")}</small></span><b><CareIcon name="right" size={19}/></b></Link>
 </div>;
}
