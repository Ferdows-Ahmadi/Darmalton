import { StaffReturnManager } from "@/components/staff/StaffReturnManager";

export default async function StaffReturnsPage({searchParams}:{searchParams:Promise<{search?:string}>}) {
  const {search}=await searchParams;
  return <StaffReturnManager key={search} initialSearch={typeof search==="string"?search.slice(0,100):""}/>;
}
