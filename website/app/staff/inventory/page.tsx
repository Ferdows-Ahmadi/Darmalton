import { Suspense } from "react";
import { UnifiedProducts } from "@/components/staff/UnifiedProducts";

export default function InventoryPage() {
  return (
    <Suspense fallback={<span className="staff-loader" />}>
      <UnifiedProducts inventory />
    </Suspense>
  );
}
