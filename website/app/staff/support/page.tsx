import { StaffSupportInbox } from "@/components/staff/StaffSupportInbox";

export default async function SupportPage({searchParams}:{searchParams:Promise<{customer?:string}>}) {
  const {customer}=await searchParams;
  return <StaffSupportInbox key={customer} customer={customer}/>;
}
