"use client";

import { ApplicationState } from "@/components/ApplicationState";

export default function ErrorBoundary({
  reset
}: {
  error: Error & { digest?: string };
  reset: () => void;
}) {
  return (
    <ApplicationState title="generalError" body="connection" retry={reset} />
  );
}
