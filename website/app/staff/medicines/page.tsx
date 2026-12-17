import { Suspense } from "react";
import { UnifiedProducts } from "@/components/staff/UnifiedProducts";

export default function MedicinesPage() {
  return (
    <Suspense fallback={<span className="staff-loader" />}>
      <UnifiedProducts />
    </Suspense>
  );
}
