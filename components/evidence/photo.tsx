// Shared by the evidence page and the results slide: names, what to say about an answer, and a photo with the thing circled.
import type { Row } from "./score.ts";

export const src = (n: string) => `/evidence/${n}.jpg`, pct = (v: number) => `${Math.floor(v * 100)}%`;
const NAMES: Record<string, string> = { "christmas tree": "Christmas tree", tekion: "Tekion", "vision hack": "Vision Hack", "coca cola": "Coca-Cola", santa: "Santa", bisleri: "Bisleri", car: "car", "defy expectations": "Defy Expectation" };
export const say = (s: string) => NAMES[s] ?? s, cap = (s: string) => s[0].toUpperCase() + s.slice(1);
// Where the thing is, circled by hand, as shares of the photo: x, y, radius of the width.
const RINGS: Record<string, [number, number, number]> = { "mic system 142029_504": [.59, .19, .2], "camera 142013_499": [.447, .53, .13], "sunscreen 143834_728": [.88, .463, .14], "plant 130453_706": [.21, .09, .14], "reframe 133006_022": [.29, .22, .21], "biscuit 134426_878": [.66, .33, .26], "chips 134426_878": [.49, .43, .2], "fire extinguisher 134410_867": [.665, .52, .18], "trash 134409_267": [.64, .5, .28], "bottle 133007_087": [.53, .45, .17], "santa 133003_088": [.5, .38, .14], "coca cola 131314_757": [.54, .485, .28], "shoe 131614_657": [.5, .6, .16], "vision hack 131425_865": [.37, .6, .22], "defy expectations 142040_436": [.47, .42, .29] };

/** About the search-only answer. */
export const firstNote = ({ c, a }: Row) => a.right ? "The first guess was right." : !c.ever_seen ? `There was never a ${say(c.thing)}. It guessed anyway.` : a.photo!.label === "unclear" ? c.note! : `No ${say(c.thing)} in this photo.`;
/** About the answer today. */
export const nowNote = ({ c, now }: Row) => c.fixed ? c.fixed.how : c.note ?? (now.photo ? `${pct(now.photo.moondream!)} sure${now.right ? ", and right." : `, but no ${say(c.thing)} in this photo.`}` : `There was never a ${say(c.thing)}, and it said so.`);

export function Pic({ n, thing }: { n: string; thing: string }) {
  const r = RINGS[`${thing} ${n}`];
  return <span className="ev-photo"><img src={src(n)} alt="" />{r && <svg viewBox="0 0 540 960" aria-hidden><circle cx={r[0] * 540} cy={r[1] * 960} r={r[2] * 540} /></svg>}</span>;
}

