import { StaffUserManager } from "@/components/staff/StaffUserManager";

export default async function StaffUsersPage({searchParams}:{searchParams:Promise<{access?:string}>}) {
  const params=await searchParams;
  return <StaffUserManager accessMode={params.access==="1"} />;
}
