import type { NextConfig } from "next";

// STATIC: plain files for GitLab Pages. Pages are .tsx, so leaving out .ts leaves out the one server route.
const shared: NextConfig = process.env.NEXT_PUBLIC_STATIC === "1" ? { output: "export", trailingSlash: true, pageExtensions: ["tsx"] } : {};
const nextConfig: NextConfig = { devIndicators: false, allowedDevOrigins: ["127.0.0.1"], ...shared };

export default nextConfig;
