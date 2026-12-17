import { redirect } from "next/navigation";
export default async function Catalogue({
  searchParams,
}: {
  searchParams: Promise<{ status?: string; filter?: string }>;
}) {
  const params = await searchParams;
  redirect(
    "/staff/medicines?filter=" +
      (/pending/i.test(params.status || params.filter || "") ? "review" : "incomplete"),
  );
}
