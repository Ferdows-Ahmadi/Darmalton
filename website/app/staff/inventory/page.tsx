import { LotRegister } from "@/components/staff/LotRegister";
import { StaffInventoryManager } from "@/components/staff/StaffInventoryManager";

export default async function StaffInventoryPage({searchParams}: {searchParams:Promise<{status?:string}>}) {
  const {status}=await searchParams;
  return <><LotRegister/><StaffInventoryManager initialStatus={status==="QUARANTINED"?status:""} /></>;
}
