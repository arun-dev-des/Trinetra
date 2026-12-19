import type { Metadata } from "next";
import { Present } from "@/components/present/Present.tsx";
import "./present.css";

export const metadata: Metadata = { title: "Where’s my…" };
export default function Page() { return <Present />; }
