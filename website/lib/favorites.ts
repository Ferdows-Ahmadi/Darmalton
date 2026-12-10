export type Pending = Record<string, {saved: boolean; revision: string}>;
export type SavedPacks = { ids: string[]; pending: Pending };
export const guestKey = "darmalton_favorite_skus_v1";
export const accountKey = (owner: string) => "darmalton_favorites_v2:" + owner;

export function readGuest(): string[] {
  const raw: unknown = JSON.parse(window.localStorage.getItem(guestKey) || "[]");
  return Array.isArray(raw) ? [...new Set(raw.filter((id): id is string => typeof id === "string"))] : [];
}
export function readSaved(key: string): SavedPacks {
  return JSON.parse(localStorage.getItem(key) || '{"ids":[],"pending":{}}') as SavedPacks;
}
export function visibleSaved(state: SavedPacks) {
  const ids = new Set(state.ids);
  for (const [id, item] of Object.entries(state.pending)) {
    if (item.saved) ids.add(id); else ids.delete(id);
  }
  return [...ids];
}
export function acknowledge(current: SavedPacks, sent: Pending, server: string[]): SavedPacks {
  const pending = {...current.pending};
  for (const [id, entry] of Object.entries(sent)) {
    if (pending[id]?.revision === entry.revision) delete pending[id];
  }
  return {ids: [...new Set(server)], pending};
}
export async function locked<T>(key: string, action: () => Promise<T> | T) {
  return navigator.locks ? navigator.locks.request(key, action) : action();
}

export function toggleGuest(id: string) {
  const ids = readGuest();
  window.localStorage.setItem(guestKey, JSON.stringify(ids.includes(id) ? ids.filter(item=>item!==id) : [...ids,id]));
  window.dispatchEvent(new Event(guestKey));
}
