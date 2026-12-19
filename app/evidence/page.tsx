import type { Metadata } from "next";
import { Evidence } from "@/components/evidence/Evidence.tsx";
import "./evidence.css";

export const metadata: Metadata = { title: "Evidence: 74% to 87%" };
export default async function Page({ searchParams }: { searchParams: Promise<{ from?: string }> }) {
  const from = Number((await searchParams).from); return <Evidence back={`/present#${from >= 1 && from <= 9 ? from : 6}`} />;
}
