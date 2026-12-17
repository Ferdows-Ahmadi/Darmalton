import { redirect } from "next/navigation";
export default async function Products({
  searchParams,
}: {
  searchParams: Promise<{ new?: string; search?: string }>;
}) {
  const params = await searchParams;
  redirect(
    "/staff/medicines" +
      (params.new ? "?add=1" : params.search ? "?search=" + encodeURIComponent(params.search) : ""),
  );
}
