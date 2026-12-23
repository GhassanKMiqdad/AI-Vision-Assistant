import type { NextConfig } from "next";

/**
 * The browser only ever talks to this origin. `/api/v1/*` is proxied to the
 * FastAPI service so that its httpOnly auth cookies stay first-party.
 */
const apiUrl = (process.env.AVA_API_URL ?? "http://localhost:8000").replace(/\/+$/, "");

const nextConfig: NextConfig = {
  // This app is a client-driven instrument behind cookie auth; every screen
  // fetches per-user data in the browser. Cache Components / PPR would add
  // little and its <Activity> route preservation would keep stale upload state
  // alive between navigations, so we keep the classic rendering model.
  cacheComponents: false,
  reactStrictMode: true,
  poweredByHeader: false,
  // Analyses and answers run inside the request, and a local vision model can take minutes.
  // Next's proxy gives up after 30 s by default; outlast the longest engine limit (10 min).
  experimental: { proxyTimeout: 660_000 },
  async rewrites() {
    return {
      // beforeFiles so `/api/...` can never be captured by the `[locale]` segment.
      beforeFiles: [{ source: "/api/v1/:path*", destination: `${apiUrl}/api/v1/:path*` }],
      afterFiles: [],
      fallback: [],
    };
  },
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "camera=(self), microphone=(), geolocation=()" },
        ],
      },
    ];
  },
};

export default nextConfig;
