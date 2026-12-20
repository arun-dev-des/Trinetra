import type { Metadata } from "next";
import { Evidence } from "@/components/evidence/Evidence.tsx";
import "./evidence.css";

export const metadata: Metadata = { title: "Evidence: 78% to 91%" };
export default function Page() { return <Evidence />; }
