// The live page at /present. Words come from content/present.json; pictures from public/present/<word>.<ext>.
// GET  → { lead, seconds, items: [{ word, slug, src, answer }] }   src is null until that word has a picture
// answer: { src, where, when } when content/present.json has an answer and public/present/real/<word>.<ext> exists: the real photo
// POST multipart "file" + "slug" → saves the picture for that word, replacing the one before
import fs from "node:fs/promises";
import path from "node:path";

export const dynamic = "force-dynamic";
const ROOT = process.cwd();
const DIR = path.join(ROOT, "public/present"), CONFIG = path.join(ROOT, "content/present.json");
const TYPES: Record<string, string> = { "image/png": "png", "image/jpeg": "jpg", "image/webp": "webp" };
const slugOf = (w: string) => w.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const PICTURE = /^(.+)\.(png|jpe?g|webp)$/i;

async function load() {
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

export async function GET() {
  try { return Response.json(await load()); }
  catch (e) { return Response.json({ message: `content/present.json: ${(e as Error).message}` }, { status: 500 }); }
}

export async function POST(req: Request) {
  const form = await req.formData().catch(() => null);
  const file = form?.get("file"), slug = String(form?.get("slug") ?? "");
  const { items } = await load();
  if (!(file instanceof File) || !items.some((i) => i.slug === slug)) return Response.json({ message: "Send a picture and one of the words on the page." }, { status: 400 });
  const ext = TYPES[file.type];
  if (!ext) return Response.json({ message: "Use a PNG, JPEG or WebP picture." }, { status: 415 });
  if (file.size > 20 * 1024 * 1024) return Response.json({ message: "That picture is over 20 MB." }, { status: 413 });
  const data = Buffer.from(await file.arrayBuffer());
  for (const f of await fs.readdir(DIR)) if (slugOf(PICTURE.exec(f)?.[1] ?? "") === slug) await fs.rm(path.join(DIR, f));
  await fs.writeFile(path.join(DIR, `${slug}.${ext}`), data);
  return Response.json(await load());
}
