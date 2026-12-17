import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  devIndicators: false,
  // Pin both the proxy and the customer UI to the same build decision.
  env: {
    NEXT_PUBLIC_DARMALTON_ORDERING_OPEN:
      process.env.NEXT_PUBLIC_DARMALTON_ORDERING_OPEN === "true" ? "true" : "false"
  },
  poweredByHeader: false,
  async headers() {
    return [{
      source: "/:path*",
      headers: [
        { key: "X-Content-Type-Options", value: "nosniff" },
        { key: "X-Frame-Options", value: "DENY" },
        { key: "Referrer-Policy", value: "no-referrer" },
        { key: "Permissions-Policy", value: "camera=(self), geolocation=(self), microphone=()" },
        { key: "Cross-Origin-Opener-Policy", value: "same-origin-allow-popups" },
        ...(process.env.NODE_ENV === "production" ?
          [{ key: "Strict-Transport-Security", value: "max-age=31536000" }] : [])
      ]
    }];
  },
  // Verification builds use a separate directory so a running `next dev`
  // process never observes production artifacts in its own `.next` cache.
  distDir: process.env.NEXT_DIST_DIR || ".next",
  output: "standalone",
  images: {
    deviceSizes: [320, 390, 640, 750, 828, 1080, 1200, 1920, 2048, 3840],
    remotePatterns: [
      { protocol: "http", hostname: "localhost", port: "8000" },
      { protocol: "http", hostname: "127.0.0.1", port: "8000" },
      { protocol: "http", hostname: "backend", port: "8000" }
    ]
  }
};

export default nextConfig;
