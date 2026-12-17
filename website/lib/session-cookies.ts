export const customerDemo = process.env.NODE_ENV !== "production" && process.env.DARMALTON_CUSTOMER_DEMO === "1";
export const accessCookie = customerDemo ? "darmalton_demo_access" : "pharmacy_access";
export const refreshCookie = customerDemo ? "darmalton_demo_refresh" : "pharmacy_refresh";

// The UUID namespaces local browser preferences. Django independently checks the owner of every API call.
export function favoritesOwner(refresh?: string) {
  if (!refresh) return null;
  try {
    const payload = JSON.parse(atob(refresh.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    return typeof payload.user_id === "string" && /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i.test(payload.user_id) ? payload.user_id : null;
  } catch { return null; }
}
