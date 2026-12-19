import type { Metadata } from "next";

export const metadata: Metadata = { title: "Trinetra" };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body style={{ margin: 0, background: "#040607" }}>{children}</body></html>;
}
