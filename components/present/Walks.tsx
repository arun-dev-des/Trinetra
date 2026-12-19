"use client";
// Two walks around the venue, and what Trinetra answered about them. Choosing a thing jumps the video to the moment it was seen.
import { useCallback, useEffect, useRef, useState } from "react";
import type { Walk } from "./How.tsx";
import { whole } from "./whole.ts";

type Row = { thing: string; at: number; sure: string; ok: boolean; note: string };
const WALKS: { name: string; size: string; score: string; src: string; rows: Row[] }[] = [
  { name: "Walk 1, 1:44 PM", size: "22 seconds, 19 photos", score: "5 of 5 right", src: "/evidence/walk-1.mp4", rows: [
    { thing: "Trash can", at: .4, sure: "96%", ok: true, note: "3.0 s" }, { thing: "Fire extinguisher", at: 1.9, sure: "100%", ok: true, note: "3.1 s" },
    { thing: "Christmas tree", at: 8.3, sure: "98%", ok: true, note: "3.1 s" }, { thing: "Biscuit", at: 17.9, sure: "81%", ok: true, note: "3.1 s" }, { thing: "Chips", at: 17.9, sure: "88%", ok: true, note: "4.9 s" } ] },
  { name: "Walk 2, 2:19 PM", size: "71 seconds, 66 photos", score: "3 of 5 right", src: "/evidence/walk-2.mp4", rows: [
    { thing: "Camera", at: 25.9, sure: "99%", ok: true, note: "12 s" }, { thing: "Music system", at: 40.3, sure: "98%", ok: true, note: "3.0 s" }, { thing: "Defy Expectation", at: 53.6, sure: "90%", ok: true, note: "3.0 s" },
    { thing: "Mic system", at: 42.4, sure: "Wrong", ok: false, note: "a speaker" }, { thing: "Christmas tree", at: 70.8, sure: "Missed", ok: false, note: "now fixed" } ] },
];
const ALL = WALKS.flatMap((w, i) => w.rows.map((_, r) => [i, r] as const));

export function Walks({ on }: Walk) {
  const videos = useRef<(HTMLVideoElement | null)[]>([]), [pick, setPick] = useState(-1), [playing, setPlaying] = useState(true), st = useRef({ pick: -1, playing: true });
  const play = useCallback((yes: boolean) => { st.current.playing = yes; setPlaying(yes); videos.current.forEach((v) => v && (yes ? void v.play().catch(() => {}) : v.pause())); if (yes) { st.current.pick = -1; setPick(-1); } }, []);
  const choose = useCallback((n: number) => {
    const [w, r] = ALL[n]; play(false); st.current.pick = n; setPick(n); const v = videos.current[w]; if (v) v.currentTime = WALKS[w].rows[r].at;
  }, [play]);
  useEffect(() => { const ends = WALKS.map((w, i) => whole(videos.current[i], w.src)); return () => ends.forEach((end) => end()); }, []);
  useEffect(() => {
    if (!on) { videos.current.forEach((v) => v?.pause()); return; }
    videos.current.forEach((v) => { if (v) v.currentTime = 0; }); play(true);
    const key = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return; const n = st.current.pick;
      if (e.key === "ArrowDown") choose(Math.min(n + 1, ALL.length - 1)); else if (e.key === "ArrowUp") choose(Math.max(n - 1, 0)); else if (e.key === " ") play(!st.current.playing); else return;
      e.preventDefault();
    };
    addEventListener("keydown", key); return () => removeEventListener("keydown", key);
  }, [on, choose, play]);
  const press = (f: () => void) => (e: React.MouseEvent<HTMLButtonElement>) => { e.stopPropagation(); if (e.detail) e.currentTarget.blur(); f(); };
  return (
    <div className="walks">{WALKS.map((w, i) => (
      <section key={w.name} aria-label={w.name}>
        <button className="walk-video" tabIndex={on ? 0 : -1} aria-label={playing ? "Pause the videos" : "Play the videos"} onClick={press(() => play(!playing))}>
          <video ref={(v) => { videos.current[i] = v; }} src={w.src} muted loop playsInline preload="auto" />{!playing && <span>{pick >= 0 && ALL[pick][0] === i ? WALKS[i].rows[ALL[pick][1]].thing : "Paused"}</span>}
        </button>
        <div className="walk-report">
          <h3>{w.name}</h3><p>{w.size}</p>
          <ul>{w.rows.map((r, k) => { const n = ALL.findIndex(([a, b]) => a === i && b === k); return (
            <li key={r.thing}><button tabIndex={on ? 0 : -1} aria-pressed={pick === n} onClick={press(() => choose(n))}>
              <svg viewBox="0 0 24 24" aria-hidden><path d={r.ok ? "M4 13l5 5L20 6" : "M5 5l14 14M19 5L5 19"} /></svg><b>{r.thing}</b><span>{r.sure}<small>{r.note}</small></span></button></li>); })}</ul>
          <p className="walk-score">{w.score}</p>
        </div>
      </section>))}</div>
  );
}
