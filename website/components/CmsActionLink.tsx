import Link from "next/link";
import { indexablePath } from "@/lib/page-policy";
import { isOrderingOpen } from "@/lib/storefront-policy";

const services = ["/cart", "/checkout", "/checkout/login", "/prescriptions/upload"];
const customerPages = [
  "/app", "/faq", "/privacy", "/terms", "/returns", "/delivery-policy", "/prescription-help",
  "/health", "/health-articles", "/favorites", "/login", "/register", "/account", "/account/support",
  "/account/orders", "/account/prescriptions", "/account/notifications"
];

// CMS campaigns may point to the storefront. Keep distribution, off-site destinations
// and unavailable intake routes out of both hero and announcement actions.
function storefrontHref(value: string) {
  if (!value.startsWith("/") || value.startsWith("//") || value.includes("\\")) return null;
  const path = value.split(/[?#]/, 1)[0].replace(/\/$/, "") || "/";
  if (indexablePath(path) || customerPages.includes(path)) return value;
  if (isOrderingOpen() && services.includes(path)) return value;
  if (/^\/(?:categories|manufacturers|collections|health|health-articles|pages)\/[-_\p{L}\p{N}]+$/u.test(path)) return value;
  return null;
}

export function CmsActionLink({
  href,
  label,
  className = "button"
}: {
  href: string;
  label: string;
  className?: string;
}) {
  const destination = storefrontHref(href);
  if (!destination) return null;
  return (
    <Link className={className} href={destination}>
      {label}
    </Link>
  );
}
