import { CounterDesk } from "@/components/staff/CounterDesk";

export default async function Page({
  searchParams,
}: {
  searchParams: Promise<{ product?: string; branch?: string }>;
}) {
  const { product, branch } = await searchParams;
  return (
    <CounterDesk
      mode="PURCHASE"
      product={typeof product === "string" ? product : undefined}
      branch={typeof branch === "string" ? branch : undefined}
    />
  );
}
