import type { MetadataRoute } from "next";
import { siteOrigin } from "@/lib/seo";

export const dynamic = "force-dynamic";
export default function robots(): MetadataRoute.Robots {
  return {
    rules: {
      userAgent: "*", allow: ["/", "/api/assets/"],
      disallow: ["/api/backend/", "/api/auth/", "/staff", "/admin", "/account", "/prescriptions", "/orders", "/checkout", "/cart", "/favorites", "/notifications", "/login", "/register", "/forgot-password", "/reset-password"]
    },
    sitemap: siteOrigin() + "/sitemap.xml"
  };
}
