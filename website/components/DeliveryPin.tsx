"use client";
import {useState} from "react";
import type {Locale} from "@/lib/locale";
type Point={latitude:number;longitude:number};
const rad=Math.PI/180;
const center={latitude:34.52,longitude:69.17};
function project(point:Point,z:number){
  const n=2**z*256;
  return [(point.longitude+180)/360*n,(1-Math.asinh(Math.tan(point.latitude*rad))/Math.PI)/2*n];
}
function unproject(x:number,y:number,z:number){
  const n=2**z*256;
  return {longitude:+((x/n*360+540)%360-180).toFixed(6),latitude:+(Math.atan(Math.sinh(Math.PI*(1-2*Math.max(0,Math.min(y,n))/n)))/rad).toFixed(6)};
}
export function DeliveryPin({locale,point,choose}:{locale:Locale;point:Point|null;choose:(p:Point)=>void}){
 const [zoom,setZoom]=useState(point?16:12);
 const [failed,setFailed]=useState(false);
 const [x,y]=project(point??center,zoom);
 const title=locale==="en"?"Tap to place or move your pin":locale==="fa-AF"?"برای تعیین موقعیت روی نقشه بزنید":"پر نقشه خپل ځای وټاکئ";
 const tiles=[];
 for(let i=Math.floor(x/256)-1;i<=Math.floor(x/256)+1;i++){
  for(let j=Math.floor(y/256)-1;j<=Math.floor(y/256)+1;j++){
   if(j<0||j>=2**zoom)continue;
   const url="https://tile.openstreetmap.org/"+zoom+"/"+((i+2**zoom)%(2**zoom))+"/"+j+".png";
   tiles.push(<span key={url} style={{position:"absolute",width:256,height:256,left:"calc(50% + "+(i*256-x)+"px)",top:"calc(50% + "+(j*256-y)+"px)"}}>
    {/* Map tiles are already sized and must be loaded directly from the map provider. */}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={url} width={256} height={256} alt="" draggable={false} onError={()=>setFailed(true)} referrerPolicy="origin"/></span>);
  }
 }
 return <div className="full">
   <p>{title}</p>
   <div dir="ltr" className="delivery-pin" role="button" tabIndex={0} aria-label={title}
   onKeyDown={e=>{
     const delta:Record<string,number[]>={ArrowUp:[0,-32],ArrowDown:[0,32],ArrowLeft:[-32,0],ArrowRight:[32,0],Enter:[0,0]," ":[0,0]};
     if(!Object.hasOwn(delta,e.key))return;
     e.preventDefault();const [dx,dy]=delta[e.key];choose(unproject(x+dx,y+dy,zoom));
   }}
   onClick={e=>{const r=e.currentTarget.getBoundingClientRect();choose(unproject(x+e.clientX-r.left-r.width/2,y+e.clientY-r.top-r.height/2,zoom));}}>
    {tiles}{point&&<span className="pin-mark"/>}
   </div>
   <div className="actions" dir="ltr">{[-1,1].map(step=><button key={step} className="secondary" type="button" disabled={zoom+step<3||zoom+step>19} onClick={()=>{setFailed(false);setZoom(zoom+step)}}>{step===1?"+":"−"}</button>)}
   <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a></div>
   {failed&&<p role="alert">{locale==="en"?"Map incomplete. Check your connection.":locale==="fa-AF"?"نقشه ناقص است. اتصال را بررسی کنید.":"نقشه نیمګړې ده. انټرنېټ وګورئ."}</p>}
 </div>
}
