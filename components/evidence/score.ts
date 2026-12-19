// The same rules as evals/score.py, so the page works its numbers out from the same data files instead of repeating them.
import practice from "@/evals/practice.json";
import venue from "@/evals/venue.json";

export type Photo = { photo: string; time: string; label: string | null; moondream: number | null; seconds: number | null };
export type Case = { thing: string; ever_seen: boolean; asked: string; photos: Photo[]; note?: string; fixed?: { photo: string; at: string; how: string } };
export type Answer = { photo: Photo | null; looks: number; right: boolean; seconds: number };
export const CASES = venue.cases as Case[], SURE = 0.8;

const grade = (c: Case, photo: Photo | null) => (photo ? photo.label === "there" : !c.ever_seen);
const guess = (c: Case): Answer => ({ photo: c.photos[0], looks: 0, right: grade(c, c.photos[0]), seconds: 0.1 });
const check = (c: Case): Answer => {
  const at = c.photos.findIndex((p) => (p.moondream ?? 0) >= SURE), looks = at < 0 ? c.photos.length : at + 1, photo = at < 0 ? null : c.photos[at];
  return { photo, looks, right: grade(c, photo), seconds: 0.1 + c.photos.slice(0, looks).reduce((s, p) => s + (p.seconds ?? 0), 0) };
};
/** The latest answer: after a fix made today, if there was one. */
const now = (c: Case, b: Answer): Answer => { const photo = c.fixed && c.photos.find((p) => p.photo === c.fixed!.photo); return photo ? { ...b, photo, right: grade(c, photo) } : b; };

export const ROWS = CASES.map((c) => { const b = check(c); return { c, a: guess(c), b, now: now(c, b) }; });
export type Row = (typeof ROWS)[number];
export const GROUPS = [
  { name: "Fixed by the check", rows: ROWS.filter((r) => !r.a.right && r.b.right) },
  { name: "Missed, then fixed today", rows: ROWS.filter((r) => !r.b.right && r.now.right) },
  { name: "Still wrong", rows: ROWS.filter((r) => !r.now.right) },
  { name: "Right every time", rows: ROWS.filter((r) => r.a.right && r.b.right) },
];
export const ORDER = GROUPS.flatMap((g) => g.rows);

// The earlier home recording that set the limit. Only its numbers are shown.
export const LIMITS = [50, 55, 60, 65, 70, 75, 80, 85, 90, 95].map((n) => ({ n, right: practice.cases.filter((c) => { const p = c.photos.find((q) => q.moondream >= n / 100); return p ? p.label === "there" : !c.ever_seen; }).length }));
