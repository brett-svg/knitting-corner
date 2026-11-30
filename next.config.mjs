/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  experimental: {
    // Requests pass through middleware (proxy.ts in Next 16), which by default keeps only the
    // first 10 MB of a body. Pattern PDFs may be 25 MB, so allow up to 30 MB; each route
    // checks its own limit.
    proxyClientMaxBodySize: 30 * 1024 * 1024,
  },
};

export default nextConfig;
