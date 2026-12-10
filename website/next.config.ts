import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  devIndicators: false,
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
