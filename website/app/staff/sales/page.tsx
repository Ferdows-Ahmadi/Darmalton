import { CounterHistory, type HistoryFilters } from "@/components/staff/CounterHistory";

export default async function Page({ searchParams }: { searchParams: Promise<HistoryFilters> }) {
  const params = await searchParams;
  return (
    <CounterHistory
      filters={Object.fromEntries(Object.entries(params).filter(([, v]) => typeof v === "string"))}
    />
  );
}
