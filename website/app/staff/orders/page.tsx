import { StaffOrderManager } from "@/components/staff/StaffOrderManager";

export default async function StaffOrdersPage({ searchParams }: {
  searchParams: Promise<{ search?: string; status?: string }>;
}) {
  const { search, status } = await searchParams;
  return <StaffOrderManager
    initialSearch={typeof search === "string" ? search.slice(0, 100) : ""}
    initialStatus={typeof status === "string" ? status : ""}
  />;
}
