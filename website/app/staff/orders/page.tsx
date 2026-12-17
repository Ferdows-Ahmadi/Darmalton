import { StaffOrderManager } from "@/components/staff/StaffOrderManager";

export default async function StaffOrdersPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const params = await searchParams;
  const read = (field: string) => (typeof params[field] === "string" ? params[field].slice(0, 100) : "");
  const uuid = (field: string) => (/^[0-9a-f-]{36}$/i.test(read(field)) ? read(field) : "");
  const filters = {
    initialSearch: read("search"),
    initialStatus: read("status"),
    scope: read("scope"),
    customer: uuid("customer"),
    id: uuid("id"),
  };
  return <StaffOrderManager key={JSON.stringify(filters)} {...filters} />;
}
