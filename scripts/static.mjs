// Builds the pitch as plain files in out/, for GitLab Pages: npm run static
import { execFileSync } from "node:child_process";
import fs from "node:fs/promises";
import { load } from "../components/present/load.ts";

execFileSync("npx", ["next", "build"], { stdio: "inherit", env: { ...process.env, NEXT_PUBLIC_STATIC: "1" } });
await fs.writeFile("out/present.json", JSON.stringify(await load()));
await fs.writeFile("out/index.html", '<!doctype html><html lang="en"><meta charset="utf-8"><title>Trinetra</title><meta http-equiv="refresh" content="0; url=/present/"><a href="/present/">Open the Trinetra slides</a></html>\n');
for (const f of await fs.readdir("out", { recursive: true })) if (f.endsWith(".DS_Store")) await fs.rm(`out/${f}`);
