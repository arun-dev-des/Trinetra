"use client";
// Opened from the two result slides. Every question, the photo each version showed, and what the check did.
import { useCallback, useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import Link from "next/link";
import live from "@/evals/live.json";
import { CASES, GROUPS, LIMITS, ORDER, ROWS, SURE, type Answer, type Photo } from "./score.ts";

const src = (n: string) => `/evidence/${n}.jpg`;
const pct = (v: number) => `${Math.floor(v * 100)}%`, clock = (t: string) => `${+t.slice(0, 2) % 12 || 12}${t.slice(2)} ${+t.slice(0, 2) < 12 ? "AM" : "PM"}`, NAMES: Record<string, string> = { "christmas tree": "Christmas tree", tekion: "Tekion", "vision hack": "Vision Hack", "coca cola": "Coca-Cola", santa: "Santa", bisleri: "Bisleri", car: "car", "defy expectations": "Defy Expectation" }, say = (s: string) => NAMES[s] ?? s, cap = (s: string) => s[0].toUpperCase() + s.slice(1);
const A = ROWS.filter((r) => r.a.right).length, B = ROWS.filter((r) => r.b.right).length, NOW = ROWS.filter((r) => r.now.right).length, N = ROWS.length;
// Where the thing is, circled by hand, as shares of the photo: x, y, radius of the width.
const RINGS: Record<string, [number, number, number]> = { "camera 142013_499": [.447, .53, .13], "sunscreen 143834_728": [.88, .463, .14], "plant 130453_706": [.21, .09, .14], "reframe 133006_022": [.29, .22, .21], "biscuit 134426_878": [.66, .33, .26], "chips 134426_878": [.49, .43, .2], "fire extinguisher 134410_867": [.665, .52, .18], "trash 134409_267": [.64, .5, .28], "bottle 133007_087": [.53, .45, .17], "santa 133003_088": [.5, .38, .14], "coca cola 131314_757": [.54, .485, .28], "shoe 131614_657": [.5, .6, .16], "vision hack 131425_865": [.37, .6, .22], "defy expectations 142040_436": [.47, .42, .29] };

export function Evidence() {
  const [back, setBack] = useState("/present#7"); // ?from=7 is the slide to go back to
  useEffect(() => { const from = Number(new URLSearchParams(location.search).get("from")); if (from >= 1 && from <= 9) setBack(`/present#${from}`); }, []);
  const [at, setAt] = useState(() => ORDER.findIndex((r) => r.c.thing === "camera")), [big, setBig] = useState<{ n: string; thing: string } | null>(null);
  const router = useRouter(), dialog = useRef<HTMLDialogElement>(null), row = ORDER[at];
  const step = useCallback((d: number) => setAt((i) => (i + d + N) % N), []);
  useEffect(() => { if (big) dialog.current?.showModal(); else dialog.current?.close(); }, [big]);
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || dialog.current?.open || (e.target as HTMLElement).closest?.("video, summary")) return;
      if (e.key === "ArrowRight") step(1); else if (e.key === "ArrowLeft") step(-1); else if (e.key === "Escape" || e.key.toLowerCase() === "e") router.push(back); else return;
      e.preventDefault();
    };
    addEventListener("keydown", key); return () => removeEventListener("keydown", key);
  }, [back, router, step]);
  // Scrolling up past the top goes back to the slide. The scroll that opened the page is swallowed until it stops.
  useEffect(() => {
    let last = performance.now(), opening = true, pull = 0, left = false;
    const wheel = (e: WheelEvent) => {
      const now = performance.now(), gap = now - last; last = now; if (e.ctrlKey || left || dialog.current?.open) return;
      if (opening && gap < 180) return e.preventDefault(); opening = false;
      if (e.deltaY >= 0 || scrollY > 0) { pull = 0; return; }
      pull = gap > 250 ? -e.deltaY : pull - e.deltaY; if (pull >= 160) { left = true; router.push(back); }
    };
    addEventListener("wheel", wheel, { passive: false }); return () => removeEventListener("wheel", wheel);
  }, [back, router]);
  useEffect(() => { const t = setTimeout(() => new Set(CASES.flatMap((c) => c.photos.map((p) => p.photo))).forEach((n) => { new Image().src = src(n); }), 600); return () => clearTimeout(t); }, []);

  const { c, a, b, now } = row;
  return (
    <main className="ev">
      <nav className="top"><Link href={back} className="back">← Back to slides</Link>
        <span><a href="#questions">{N} things</a><a href="#recording">Recording</a><a href="#live">{live.length} questions</a><a href="#limit">The 80% limit</a></span></nav>

      <header>
        <h1>From {Math.round((A / N) * 100)}% right to {Math.round((NOW / N) * 100)}%.</h1>
        <p>{N} things we asked for here today, after 11 AM. Pick one to see the photos.</p>
      </header>

      <section id="questions" className="explore">
        <div className="list">{GROUPS.map((g, i) => <div key={g.name} role="group" aria-label={g.name}>
          <h3>{g.name} <span>{g.rows.length}</span></h3>
          <div className={i === 3 ? "two" : ""}>{g.rows.map((r) => <button key={r.c.thing} aria-pressed={r === row} onClick={() => setAt(ORDER.indexOf(r))}><Dot ok={r.a.right} /><Dot ok={r.now.right} />{cap(say(r.c.thing))}</button>)}</div>
        </div>)}
          <p className="key"><Dot ok /> right <Dot ok={false} /> wrong. First dot: search only. Second: Trinetra now. We added the white circles by hand and hid people’s faces.</p>
        </div>

        <div className="case">
          <div className="ev-ask"><h2 aria-live="polite">“Where’s my {say(c.thing)}?”</h2>
            <div className="move"><button onClick={() => step(-1)} aria-label="Previous question">←</button><span>{at + 1} of {N}</span><button onClick={() => step(1)} aria-label="Next question">→</button></div></div>
          <div className="pair">
            <Shown title="Search only" thing={c.thing} x={a} open={setBig} note={a.right ? "The first guess was right." : !c.ever_seen ? `There was never a ${say(c.thing)}. It guessed anyway.` : a.photo!.label === "unclear" ? c.note! : `No ${say(c.thing)} in this photo.`} />
            <Shown title="Trinetra now" thing={c.thing} x={now} open={setBig} note={c.fixed ? c.fixed.how : c.note ?? (now.photo ? `${pct(now.photo.moondream!)} sure${now.right ? ", and right." : `, but no ${say(c.thing)} in this photo.`}` : `There was never a ${say(c.thing)}, and it said so.`)} />
            <div className="ev-steps">
              <h3>What the check did</h3>
              <ol>{c.photos.map((p, i) => <Step key={p.photo} p={p} i={i} b={b} thing={c.thing} open={setBig} />)}</ol>
              <p>Asked at {c.asked}. It stops at the first photo it’s {pct(SURE)} sure of. Checking these took {b.seconds.toFixed(1)} seconds on an iPhone 15.</p>
            </div>
          </div>
        </div>
      </section>

      <section id="recording" className="split">
        <div><h2>One of the recordings it searched</h2><p>A walk past the bin, the Christmas tree and the snacks, at 1:44 PM. One photo a second, played at twice the speed.</p><p>Biscuit, chips, trash, fire extinguisher and Christmas tree were all found from this walk.</p></div>
        <video src="/evidence/recording.mp4" poster={src("134416_476")} controls muted loop playsInline preload="metadata" aria-label="Photos of the 1:44 PM walk, played as a video" />
      </section>

      <section id="live"><h2>{live.length} real questions since 11 AM</h2>
        <p>Half took under 4 seconds. The slow ones are mostly “I haven’t seen it”, because it checks up to six photos before saying no.</p>
        <Live />
      </section>

      <section id="limit" className="split">
        <div><h2>80% wasn’t a lucky pick</h2><p>The check must be 80% sure before it shows a photo. We set that on an earlier recording of 24 things, before any question on this page.</p><p>Any limit we tried from 70% to 85% gave the same 22 of 24 there. That’s up from 17 with search only.</p></div>
        <Limits />
      </section>

      <section className="split"><div><h2>How we scored it</h2></div>
        <ul><li>One score per thing. If we asked more than once, we kept the worst answer.</li><li>The check alone got {B} of {N}. We fixed two failures today and asked those again, which made it {NOW}.</li><li>We marked the photos by eye. If we couldn’t tell, it counts as wrong.</li><li>We left out things it answered with photos from before 11 AM.</li><li>Run it yourself: <code>python3 evals/score.py</code></li></ul>
      </section>

      <dialog ref={dialog} onClose={() => setBig(null)} onClick={() => setBig(null)}>{big && <><Pic n={big.n} thing={big.thing} /><p>Taken at {CASES.flatMap((q) => q.photos).find((p) => p.photo === big.n)?.time} <button>Close</button></p></>}</dialog>
    </main>
  );
}

const Dot = ({ ok }: { ok: boolean }) => <i className={ok ? "ev-mark ok" : "ev-mark no"} role="img" aria-label={ok ? "right" : "wrong"}>{ok ? "✓" : "✕"}</i>;

function Pic({ n, thing }: { n: string; thing: string }) {
  const r = RINGS[`${thing} ${n}`];
  return <span className="ev-photo"><img src={src(n)} alt="" />{r && <svg viewBox="0 0 540 960" aria-hidden><circle cx={r[0] * 540} cy={r[1] * 960} r={r[2] * 540} /></svg>}</span>;
}

type Open = (v: { n: string; thing: string }) => void;
function Shown({ title, thing, x, note, open }: { title: string; thing: string; x: Answer; note: string; open: Open }) {
  return (
    <figure className={x.right ? "ok" : "no"}>
      <figcaption><h3>{title}</h3><b><Dot ok={x.right} />{x.right ? "Right" : "Wrong"}</b></figcaption>
      {x.photo ? <button className="zoom" onClick={() => open({ n: x.photo!.photo, thing })} aria-label={`Enlarge the photo from ${x.photo.time}`}><Pic n={x.photo.photo} thing={thing} /></button>
        : <div className="none"><p>“I don’t think I’ve seen a {say(thing)}.”</p></div>}
      <p>{note}</p>
    </figure>
  );
}

function Step({ p, i, b, thing, open }: { p: Photo; i: number; b: Answer; thing: string; open: Open }) {
  const used = i < b.looks, shown = b.photo === p;
  return (
    <li className={used ? (shown ? "shown" : "") : "unused"}>
      <button onClick={() => open({ n: p.photo, thing })} aria-label={`Enlarge the photo from ${p.time}`}><img src={src(p.photo)} alt="" /></button>
      <div><b>{used ? `${pct(p.moondream!)} sure` : "Not checked"}{shown ? ", so it showed this" : ""}</b>
        {used && <span className="bar"><i style={{ width: `${p.moondream! * 100}%` }} /><u style={{ left: `${SURE * 100}%` }} /></span>}
        <small>{p.time}{p.label && ". "}{!p.label ? "" : p.label === "there" ? `Has the ${say(thing)}` : p.label === "unclear" ? "Too unclear to tell" : `No ${say(thing)}`}</small></div>
    </li>
  );
}

function Limits() {
  return (
    <svg viewBox="0 0 1000 400" role="img" aria-label={`Right answers out of 24 at each limit: ${LIMITS.map((l) => `${l.n}%: ${l.right}`).join(", ")}`}>
      <text x="0" y="22" className="t">Right answers, out of 24</text>
      {LIMITS.map((l, i) => { const x = i * 100 + 12, h = l.right * 11.5; return <g key={l.n} className={l.n === 80 ? "now" : ""}>
        <title>{`${l.n}% limit: ${l.right} of 24 right`}</title><rect x={x - 12} y="40" width="100" height="350" fill="transparent" />
        <path d={`M${x} 340V${340 - h + 6}q0-6 6-6h64q6 0 6 6V340z`} /><text x={x + 38} y={340 - h - 12} className="v">{l.right}</text><text x={x + 38} y="374" className="x">{l.n}%</text></g>; })}
      <line x1="0" x2="1000" y1="340" y2="340" />
    </svg>
  );
}

function Live() {
  const [tip, setTip] = useState<number | null>(null), W = 1600, H = 360, L = 60, x = (i: number) => L + 16 + (i / (live.length - 1)) * (W - L - 32), y = (s: number) => H - 44 - (s / 30) * (H - 64);
  const t = tip === null ? null : live[tip], sorted = live.map((q) => q.seconds).sort((m, n) => m - n), mid = (sorted[live.length / 2 - 1] + sorted[live.length / 2]) / 2;
  return (
    <div className="live">
      <p className="legend"><i className="full" /> Showed a photo <i className="hollow" /> Said “not seen”<span>Seconds to answer, in the order they were asked</span></p>
      <div className="plot"><svg viewBox={`0 0 ${W} ${H}`} role="img" aria-label={`Seconds to answer for ${live.length} questions. Median ${mid.toFixed(1)}, slowest ${sorted.at(-1)}.`} onPointerLeave={() => setTip(null)}>
        {[0, 10, 20, 30].map((s) => <g key={s}><line x1={L} x2={W} y1={y(s)} y2={y(s)} /><text x={L - 14} y={y(s) + 8} className="y">{s}</text></g>)}
        {live.map((q, i) => <g key={i} onPointerEnter={() => setTip(i)}><rect x={x(i) - 11} y="0" width="22" height={H} fill="transparent" /><circle cx={x(i)} cy={y(q.seconds)} r={tip === i ? 11 : 8} className={q.found ? "full" : "hollow"} /></g>)}
        <line x1={L} x2={W} y1={y(mid)} y2={y(mid)} className="mid" /><text x={L + 16} y={H - 8} className="s">First question, {clock(live[0].at)}</text><text x={W} y={H - 8} className="y">Last, {clock(live.at(-1)!.at)}</text>
      </svg>
        {t && <div className="ev-tip" style={{ left: `${(x(tip!) / W) * 100}%`, top: `${(y(t.seconds) / H) * 100}%`, translate: `${tip! > 60 ? "-100%" : tip! < 12 ? "0" : "-50%"} ${t.seconds > 18 ? "18px" : "calc(-100% - 16px)"}` }}><b>{cap(t.thing)}</b>{t.seconds.toFixed(1)} s, {t.found ? "showed a photo" : "said not seen"}, {clock(t.at)}</div>}
      </div>
      <p>Dashed line: the middle answer, {mid.toFixed(1)} seconds. Slowest: {sorted.at(-1)} seconds.</p>
      <details><summary>Show all {live.length} as a table</summary><div className="scroll"><table><thead><tr><th>Time</th><th>Asked for</th><th>Answer</th><th>Photos checked</th><th>Seconds</th></tr></thead>
        <tbody>{live.map((q, i) => <tr key={i}><td>{clock(q.at)}</td><td>{cap(q.thing)}</td><td>{q.found ? "Showed a photo" : "Not seen"}</td><td>{q.photos}</td><td>{q.seconds.toFixed(1)}</td></tr>)}</tbody></table></div></details>
    </div>
  );
}
