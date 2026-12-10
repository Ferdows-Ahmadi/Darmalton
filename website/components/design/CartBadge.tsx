"use client";
import {useEffect,useState} from "react";
import {apiFetch} from "@/lib/api";
import {guestCart} from "@/lib/guest-cart";
import type {Cart} from "@/lib/types";
import {formatNumber} from "@/lib/locale";
import {useLocale} from "../LocaleProvider";
export function CartBadge({authenticated}:{authenticated:boolean}){
 const [count,setCount]=useState(0);const {locale}=useLocale();
 useEffect(()=>{let latest=0;const ctr=new AbortController(); const update=async()=>{const n=++latest;try{const c=authenticated?await apiFetch<Cart>("cart/",{signal:ctr.signal}):guestCart();if(n===latest&&!ctr.signal.aborted)setCount(c.items.reduce((s,i)=>s+i.quantity,0));}catch{/* A temporary connection failure keeps the last known count. */}};
 void update();window.addEventListener("darmalton-cart-changed",update);window.addEventListener("storage",update);return()=>{ctr.abort();window.removeEventListener("darmalton-cart-changed",update);window.removeEventListener("storage",update)}},[authenticated]);
 return count>0?<b className="care-cart-badge" aria-live="polite">{formatNumber(count,locale)}</b>:null;
}
