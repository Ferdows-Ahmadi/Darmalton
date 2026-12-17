// Explicit build-time switch. Production images omit it. A runtime environment
// override alone must not open the public storefront.
export function isOrderingOpen(): boolean {
  return process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN === "true";
}

export function closedStorefrontWrite(path: string[], method: string) {
  if (isOrderingOpen() || ["GET", "HEAD", "OPTIONS"].includes(method))
    return false;
  const [resource, action, subAction] = path;
  if (resource === "support" || resource === "payments") return true;
  if (resource === "orders" || resource === "prescriptions") {
    // Existing cancellations remain possible. Do not allow reorder, cart
    // authorization or any newly added write action through this gate.
    return !(
      method === "POST" &&
      action &&
      subAction === "cancel" &&
      path.length === 3
    );
  }
  if (resource === "cart") return method !== "DELETE";
  return false;
}
