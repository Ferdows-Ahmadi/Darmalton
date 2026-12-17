const paths = {
  home:"m3 10 9-7 9 7v10H15v-6H9v6H3z",
  categories:"M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z",
  rx:"M5 3h12l2 2v16H5z M8 7h4c3 0 3 4 0 4H8m0 3V7m3 4 5 6m-1-5-4 6",
  orders:"m3 7 9-4 9 4v12l-9 3-9-3z m0 0 9 4 9-4m-9 4v11",
  account:"M8 8a4 4 0 1 0 8 0 4 4 0 0 0-8 0 M4 21v-2c0-6 16-6 16 0v2z",
  bell:"M18 9a6 6 0 0 0-12 0c0 6-3 7-3 8h18c0-1-3-2-3-8z M10 20q2 3 4 0",
  cart:"M2 3h3l3 12h11l3-9H6 M8 20a1 1 0 1 0 2 0 1 1 0 0 0-2 0 M17 20a1 1 0 1 0 2 0 1 1 0 0 0-2 0",
  search:"M3 10a7 7 0 1 0 14 0 7 7 0 0 0-14 0m12 5 6 6",
  support:"M4 14v-3a8 8 0 0 1 16 0v3 M4 11h3v7H4z M17 11h3v7h-3z M18 18q0 3-6 3",
  heart:"M12 21 3 12C-2 4 8 0 12 6c4-6 14-2 9 6z",
  share:"M12 15V2m-5 5 5-5 5 5 M5 10H3v11h18V10h-2",
  back:"M20 12H4m7-7-7 7 7 7",
  right:"m9 5 7 7-7 7",
  menu:"M3 6h18M3 12h18M3 18h18",
  camera:"M2 7h5l2-3h6l2 3h5v14H2z M8 13a4 4 0 1 0 8 0 4 4 0 0 0-8 0",
  photo:"M3 3h18v18H3z M3 17l6-6 4 4 3-3 5 5",
  check:"m4 12 5 5L20 6",
  truck:"M2 5h12v11H2z M14 9h4l4 5v2h-8z M4 18a2 2 0 1 0 4 0 2 2 0 0 0-4 0 M16 18a2 2 0 1 0 4 0 2 2 0 0 0-4 0"
} as const;
export type CareIconName=keyof typeof paths;
export function CareIcon({name,size=22}:{name:CareIconName;size?:number}) {
 return <svg aria-hidden="true" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round"><path d={paths[name]}/></svg>;
}
