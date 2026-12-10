"use client";
import { createContext, useCallback, useContext, useEffect, useMemo, useState } from "react";
import { apiFetch } from "@/lib/api";
import { accountKey, acknowledge, guestKey, locked, readGuest, toggleGuest, readSaved, visibleSaved, type Pending } from "@/lib/favorites";

type Favorites = {ids: string[] | null; toggle: (id: string) => Promise<void>};
const Context = createContext<Favorites>({ids:null, toggle:async () => {}});
export function useFavorites() { return useContext(Context); }

export function FavoritesProvider({owner, authenticated, children}: {
  owner: string | null; authenticated: boolean; children: React.ReactNode;
}) {
  const key = owner ? accountKey(owner) : guestKey;
  const [view, setView] = useState<{key:string; ids:string[]} | null>(null);
  const refresh = useCallback(() => {
    const ids = owner ? visibleSaved(readSaved(key)) : readGuest();
    setView(previous => previous?.key === key && JSON.stringify(previous.ids) === JSON.stringify(ids) ? previous : {key, ids});
  }, [key, owner]);
  useEffect(() => {
    let alive = true;
    if (authenticated && !owner) return;
    const update = () => { if (alive) refresh(); };
    async function sync() {
      if (!owner) { update(); return; }
      await locked(key + ":sync", async () => {
        if (!alive) return;
        const pending = await locked(key, () => {
          const state = readSaved(key);
          const guest = readGuest();
          if (guest.length) {
            for (const id of guest) state.pending[id] ??= {saved:true, revision:crypto.randomUUID()};
            localStorage.setItem(key, JSON.stringify(state));
            localStorage.removeItem(guestKey);
          }
          update();
          return state.pending;
        });
        // The server limits each patch. Repeat until all saved offline changes are delivered.
        const batch: Pending = Object.fromEntries(Object.entries(pending).slice(0,60));
        const entries = Object.entries(batch);
        const options: RequestInit = {headers:{"X-Favorites-Owner":owner}};
        if (entries.length) {
          options.method = "PATCH";
          options.body = JSON.stringify({add:entries.filter(([,v]) => v.saved).map(([id]) => id),
            remove:entries.filter(([,v]) => !v.saved).map(([id]) => id)});
        }
        const response = await apiFetch<{medicine_ids:string[]}>("accounts/favorites/", options);
        if (!alive) return;
        await locked(key, () => {
          const state = acknowledge(readSaved(key), batch, response.medicine_ids);
          const serialized = JSON.stringify(state);
          if (localStorage.getItem(key) !== serialized) localStorage.setItem(key, serialized);
          update();
          if (Object.keys(state.pending).length) queueMicrotask(trigger);
        });
      });
    }
    function trigger() { void sync().catch(() => { /* Offline deltas remain with their owner for the next retry. */ }); }
    function storage(event: StorageEvent) { if (event.key === key || event.key === null) update(); }
    try { update(); trigger(); } catch { setView({key, ids:[]}); }
    const timer = owner ? window.setInterval(() => { if (!document.hidden && navigator.onLine) trigger(); },30000) : undefined;
    window.addEventListener("storage",storage);
    window.addEventListener("focus",trigger);
    window.addEventListener("online",trigger);
    window.addEventListener(key,trigger);
    return () => {alive=false; clearInterval(timer);window.removeEventListener("storage",storage);
      window.removeEventListener("focus",trigger);window.removeEventListener("online",trigger);window.removeEventListener(key,trigger);};
  }, [authenticated, key, owner, refresh]);
  const toggle = useCallback(async (id: string) => {
    if (authenticated && !owner) throw Error("Account unavailable");
    await locked(key, () => {
      if (owner) {
        const state = readSaved(key);
        state.pending[id] = {saved:!visibleSaved(state).includes(id), revision:crypto.randomUUID()};
        localStorage.setItem(key,JSON.stringify(state));
      } else {
        toggleGuest(id);
      }
      refresh();
    });
    if (owner) window.dispatchEvent(new Event(key));
  }, [authenticated,key,owner,refresh]);
  const value = useMemo(() => ({ids:view?.key===key ? view.ids : null,toggle}),[key,toggle,view]);
  return <Context.Provider value={value}>{children}</Context.Provider>;
}

