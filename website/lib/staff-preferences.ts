type Preferences = {compactTables:boolean;reduceMotion:boolean;refreshMinutes:string};
const key = "darmalton-staff-preferences";

export function readPreferences():Preferences {
  try {
    const value=JSON.parse(localStorage.getItem(key)||"{}");
    return {
      compactTables:value.compactTables===true,
      reduceMotion:value.reduceMotion===true,
      refreshMinutes:["2","5","10","manual"].includes(value.refreshMinutes)?value.refreshMinutes:"5"
    };
  } catch {return {compactTables:false,reduceMotion:false,refreshMinutes:"5"};}
}
export function applyPreferences(value:Preferences) {
  const root=document.querySelector(".staff-root");
  root?.classList.toggle("staff-compact",value.compactTables);
  root?.classList.toggle("staff-reduce-motion",value.reduceMotion);
}
export function savePreferences(value:Preferences) {
  try {localStorage.setItem(key,JSON.stringify(value));applyPreferences(value);return true;}
  catch {return false;}
}
