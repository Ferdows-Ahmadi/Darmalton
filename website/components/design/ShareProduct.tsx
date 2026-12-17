"use client";
import {useState} from "react";
import {CareIcon} from "./CareIcon";
import {useLocale} from "../LocaleProvider";
import {words} from "@/lib/design-copy";
export function ShareProduct({name}:{name:string}){
 const {locale}=useLocale(),[message,setMessage]=useState("");
 const label=words(locale,"Share product","اشتراک‌گذاری محصول","توکی شریک کړئ");
 async function share(){const url=location.href;try{if(navigator.share)await navigator.share({title:name,url});else if(navigator.clipboard){await navigator.clipboard.writeText(url);setMessage(words(locale,"Link copied","پیوند کاپی شد","لینک کاپي شو"))}else setMessage(url)}catch(e){if(!(e instanceof DOMException&&e.name==="AbortError"))setMessage(url)}}
 return <span className="care-share"><button type="button" onClick={share} aria-label={label} title={label}><CareIcon name="share" size={19}/></button>{message&&<small role="status" dir="auto">{message}</small>}</span>
}
