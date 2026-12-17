import { CareIcon, type CareIconName } from "@/components/design/CareIcon";

const paths: Record<string, string> = {
  medicine: "M4 19a5 5 0 0 1 0-7l8-8a5 5 0 1 1 7 7l-8 8a5 5 0 0 1-7 0M8 8l7 7",
  inventory: "M3 4h18v4H3zM5 8v12h14V8M10 12h4",
  shield: "M12 2 4 5v6q0 7 8 11 8-4 8-11V5zM8.5 12l2.5 2.5 5-5",
  wallet: "M20 7H5a2 2 0 0 1-.4-4L17 2v5M3 5v13a2 2 0 0 0 2 2h15V7M21 11h-6v5h6z",
  card: "M3 5h18v14H3zM3 10h18M7 15h3",
  chart: "M3 3v18h18M8 16v-4m5 4V6m5 10V9",
  settings: "M3 7h5m4 0h9M3 17h9m4 0h5M8 5h4v4H8zM12 15h4v4h-4z",
  moon: "M20.5 14A9 9 0 0 1 10 3a9 9 0 1 0 10.5 11Z",
  sun: "M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1M7 12a5 5 0 1 1 10 0 5 5 0 1 1-10 0",
  close: "M6 6l12 12M6 18 18 6",
  logout: "M10 4H4v16h6M9 12h12m-5-5 5 5-5 5",
  plus: "M12 4v16M4 12h16",
  refresh: "M4 9a8 8 0 0 1 14-3l2 3m0-5v5h-5M20 15a8 8 0 0 1-14 3l-2-3m0 5v-5h5",
  location: "M19 10q0 5-7 12-7-7-7-12a7 7 0 0 1 14 0M10 10a2 2 0 1 1 4 0 2 2 0 1 1-4 0"
};
export function StaffIcon({ name, size = 19 }: { name: string; size?: number }) {
  return paths[name]
    ? <svg aria-hidden="true" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round"><path d={paths[name]} /></svg>
    : <CareIcon name={name as CareIconName} size={size}/>;
}
