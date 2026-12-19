// The words and pictures of the live page, read from content/present.json and public/present. Used by /api/present and by scripts/static.mjs.
import fs from "node:fs/promises";
import path from "node:path";

const ROOT = process.cwd();
export const DIR = path.join(ROOT, "public/present");
const CONFIG = path.join(ROOT, "content/present.json");
export const slugOf = (w: string) => w.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
export const PICTURE = /^(.+)\.(png|jpe?g|webp)$/i;

export async function load() {
  const c = JSON.parse(await fs.readFile(CONFIG, "utf8")) as { lead: string; seconds: number; words: string[]; opening?: string; answers?: Record<string, { where: string; when: string }> };
  await fs.mkdir(DIR, { recursive: true });
  const files = await fs.readdir(DIR), real = await fs.readdir(path.join(DIR, "real")).catch(() => [] as string[]);
  const items = await Promise.all(c.words.map(async (word) => {
    const slug = slugOf(word), file = files.find((f) => slugOf(PICTURE.exec(f)?.[1] ?? "") === slug);
    const v = file ? Math.round((await fs.stat(path.join(DIR, file))).mtimeMs) : 0;
    const shot = real.find((f) => slugOf(PICTURE.exec(f)?.[1] ?? "") === slug), said = c.answers?.[word];
    const answer = shot && said ? { ...said, src: `/present/real/${encodeURIComponent(shot)}?v=${Math.round((await fs.stat(path.join(DIR, "real", shot))).mtimeMs)}` } : null;
    return { word, slug, answer, src: file ? `/present/${encodeURIComponent(file)}?v=${v}` : null };
  }));
  // opening: the word the page waits on at the start, with public/present/opening.<ext>
  const first = files.find((f) => PICTURE.exec(f)?.[1] === "opening");
  const opening = first && c.opening ? { word: c.opening, src: `/present/${first}?v=${Math.round((await fs.stat(path.join(DIR, first))).mtimeMs)}` } : null;
  return { lead: c.lead, seconds: c.seconds, opening, items };
}
