"use client";
// The result, with its evidence on the slide: pick a thing to see the photo each version showed. Click a photo to enlarge it. The evidence page has the rest.
import { useCallback, useEffect, useRef, useState } from "react";
import { ORDER, type Answer } from "../evidence/score.ts";
import { cap, nowNote, Pic, say, src } from "../evidence/photo.tsx";
import type { Walk } from "./How.tsx";

const N = ORDER.length, COLS = 4, FIRST = ORDER.filter((r) => r.a.right).length, NOW = ORDER.filter((r) => r.now.right).length;
const share = (n: number) => `${Math.round((n / N) * 100)}%`;
export const RESULT = { title: <>From {share(FIRST)} right to {share(NOW)}.</>, checked: ORDER.filter((r) => r.b.right).length, now: NOW };
const START = Math.max(ORDER.findIndex((r) => r.c.thing === "camera"), 0);

export function Results({ on }: Walk) {
  const [at, setAt] = useState(START), [big, setBig] = useState<string | null>(null), st = useRef({ at: START, big: false }), row = ORDER[at], { c } = row;
  const pick = useCallback((n: number) => { st.current.at = n; setAt(n); }, []), zoom = useCallback((n: string | null) => { st.current.big = !!n; setBig(n); }, []);
  useEffect(() => {
    if (!on) { zoom(null); return; }
    const key = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      if (e.key === "Escape" && st.current.big) zoom(null); else if (e.key === "ArrowDown" || e.key === "ArrowUp") { zoom(null); pick((st.current.at + (e.key === "ArrowDown" ? 1 : -1) + N) % N); } else return;
      e.preventDefault();
    };
    addEventListener("keydown", key); return () => removeEventListener("keydown", key);
  }, [on, pick, zoom]);
  const press = (f: () => void) => (e: React.MouseEvent<HTMLButtonElement>) => { e.stopPropagation(); if (e.detail) e.currentTarget.blur(); f(); };
  const panel = (name: string, right: number, x: Answer) => (
    <figure><figcaption><strong>{share(right)}</strong><span>{name}<br />{right} of {N} right</span></figcaption>
      {x.photo ? <button tabIndex={on ? 0 : -1} onClick={press(() => zoom(x.photo!.photo))} aria-label={`Enlarge the photo from ${x.photo.time}`}><Pic n={x.photo.photo} thing={c.thing} /><Verdict ok={x.right} text={x.right ? "Right" : `No ${say(c.thing)} here`} /></button>
        : <div className="said"><p>“I don’t think I’ve seen a {say(c.thing)}.”</p><Verdict ok={x.right} text={x.right ? "Right" : "Wrong"} /></div>}</figure>
  );
  return (
    <div className="results">
      <ul style={{ gridTemplateColumns: `repeat(${COLS}, 1fr)` }}>{ORDER.map((r, i) => <li key={r.c.thing}><button tabIndex={on ? 0 : -1} aria-pressed={i === at} onClick={press(() => pick(i))}>
        {r.now.photo ? <img src={src(r.now.photo.photo)} alt="" /> : <em aria-hidden>No</em>}<span><b>{cap(say(r.c.thing))}</b><small>{!r.now.right ? "✕ Still wrong" : !r.now.photo ? "✓ Never seen" : r.a.right && r.b.right ? "✓ Right" : "✓ Fixed"}</small></span></button></li>)}</ul>
      <section aria-live="polite" aria-label={cap(say(c.thing))}>{panel("Search only", FIRST, row.a)}{panel("Trinetra now", NOW, row.now)}<p>{nowNote(row)}</p></section>
      {big && <button className="results-big" onClick={press(() => zoom(null))} aria-label="Close the photo"><Pic n={big} thing={c.thing} /></button>}
    </div>
  );
}

const Verdict = ({ ok, text }: { ok: boolean; text: string }) => <i className={ok ? "ok" : "no"}>{ok ? "✓" : "✕"} {text}</i>;
