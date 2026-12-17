"use client";
import Link from "next/link";
import {useStaffText,useWorklist} from "./worklist";
import {useLocale} from "@/components/LocaleProvider";
import {formatNumber} from "@/lib/locale";

type Driver={courier_id:string;courier__first_name:string;courier__last_name:string;completed:number;failed:number;in_progress:number};
type Work={today:number;cancelled:number;active:number;declined:number;delivered:number;low:number;expiring:number;expired:number;out:number|null;pending:number|null;messages:number|null;closed:boolean;couriers:Driver[]};
export function Workload({revision}:{revision:number}){
 const t=useStaffText();
 const {locale}=useLocale();
 const {data,failed}=useWorklist<Work>("staff/overview/",revision);
 if (!data) return <p role="status">{failed?t("Overview unavailable","خلاصه در دسترس نیست","لنډیز نشته"):"…"}</p>;
 const rows:[number|null,string,string][]=[
 [data.today,t("Orders today","سفارش‌های امروز","د نن فرمایشونه"),"orders"],
 [data.cancelled,t("Today’s orders cancelled","سفارش‌های لغو شدهٔ امروز","د نن لغوه شوي فرمایشونه"),"orders?status=CANCELLED"],
 [data.active,t("Active deliveries","تحویل‌های جاری","روانې سپارنې"),"deliveries"],
 [data.declined,t("Awaiting reassignment","منتظر واگذاری مجدد","بیا سپارلو ته منتظر"),"deliveries"],
 [data.delivered,t("Delivered to date","تحویل شده تا امروز","تر نن پورې سپارل شوي"),"deliveries"],
 [data.pending,t("Catalogue reviews","بازبینی فهرست","د لړلیک کتنې"),"catalogue"],
 [data.messages,t("Open conversations","پیام‌های باز","خلاصې خبرې"),"support"],
 [data.out,t("Out of stock","بدون موجودی","زېرمې نشته"),"reports"],
 [data.low,t("Low stock","موجودی کم","لږې زېرمې"),"reports"],
 [data.expiring,t("Expiring soon","نزدیک انقضا","ژر ختمېدونکي"),"inventory"],
 [data.expired,t("Expired lots","بچ‌های منقضی","ختمې شوې جوپې"),"inventory"]
 ];
 return <section className="ops-box">
 <header className="ops-heading"><h2>{t("Operations","عملیات","چارې")}</h2>{data.closed&&<strong>{t("Commercial orders closed","سفارش تجارتی بسته است","سوداګریز فرمایشونه بند دي")}</strong>}</header>
 <div className="store-grid">{rows.map(([value,title,path])=>value!==null&&<Link key={title} className="ops-row" href={"/staff/"+path}>{title} <strong>{formatNumber(value,locale)}</strong></Link>)}</div>
 {data.couriers.length>0&&<><h3>{t("Courier performance","عملکرد پیک‌ها","د لېږدوونکو کړنې")}</h3>
 {data.couriers.map(c=><div className="ops-row" key={c.courier_id}><bdi>{c.courier__first_name} {c.courier__last_name}</bdi>
 <span>{t("Delivered","تحویل شده","سپارل شوي")} {c.completed} · {t("Active","جاری","روان")} {c.in_progress} · {t("Failed or returned","ناموفق یا برگشتی","ناکام یا بېرته راغلي")} {c.failed}</span></div>)}</>}
 </section>
}
