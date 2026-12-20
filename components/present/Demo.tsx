"use client";
// The app itself: a narrated screen recording from 20 December, 5:41 PM. Space or a click plays it, ↑ ↓ jump between the parts, M mutes.
import { useCallback, useEffect, useRef, useState } from "react";
import type { Walk } from "./How.tsx";
import { whole } from "./whole.ts";

const PARTS = [
  { at: 0, name: "It remembers my walks", note: "Two walks at the venue, kept on the phone" },
  { at: 60.5, name: "“Where is the Christmas tree?”", note: "Found. Seen 1 day ago" },
  { at: 76.5, name: "“Where is biscuit?”", note: "Found. Seen 1 day ago" },
  { at: 88, name: "“Where is trash can?”", note: "Found. Seen 1 day ago" },
  { at: 101, name: "“Where is the word Defy Expectations?”", note: "Found. Seen 1 day ago" },
  { at: 115.5, name: "All in airplane mode", note: "No internet. It runs on the phone" },
];
const clock = (s: number) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;

export function Demo({ on }: Walk) {
  const video = useRef<HTMLVideoElement>(null), [now, setNow] = useState(0), [playing, setPlaying] = useState(false), [muted, setMuted] = useState(false);
  const part = PARTS.findLastIndex((p) => now >= p.at - .05);
  const toggle = useCallback(() => { const v = video.current; if (v) { if (v.paused) void v.play().catch(() => {}); else v.pause(); } }, []);
  const jump = useCallback((n: number) => { const v = video.current; if (v) { v.currentTime = PARTS[Math.min(Math.max(n, 0), PARTS.length - 1)].at; setNow(v.currentTime); } }, []);
  useEffect(() => whole(video.current, "/evidence/demo.mp4"), []);
  useEffect(() => {
    const v = video.current; if (!v) return; if (!on) { v.pause(); return; } v.currentTime = 0;
    const key = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return; const here = PARTS.findLastIndex((p) => v.currentTime >= p.at - .05);
      if (e.key === " ") toggle(); else if (e.key === "ArrowDown") jump(here + 1); else if (e.key === "ArrowUp") jump(v.currentTime - PARTS[here].at > 2 ? here : here - 1); else if (e.key.toLowerCase() === "m") v.muted = !v.muted; else return;
      e.preventDefault();
    };
    addEventListener("keydown", key); return () => removeEventListener("keydown", key);
  }, [on, jump, toggle]);
  const press = (f: () => void) => (e: React.MouseEvent<HTMLButtonElement>) => { e.stopPropagation(); if (e.detail) e.currentTarget.blur(); f(); };
  return (
    <div className="demo">
      <ol>{PARTS.map((p, i) => <li key={p.name}><button tabIndex={on ? 0 : -1} aria-current={i === part ? "step" : undefined} onClick={press(() => { jump(i); if (video.current?.paused) toggle(); })}>
        <time>{clock(p.at)}</time><b>{p.name}</b><span>{p.note}</span></button></li>)}</ol>
      <button className="demo-phone" tabIndex={on ? 0 : -1} aria-label={playing ? "Pause the demo" : "Play the demo"} onClick={press(toggle)}>
        <video ref={video} src="/evidence/demo.mp4" playsInline preload="auto" onTimeUpdate={(e) => setNow(e.currentTarget.currentTime)} onPlay={() => setPlaying(true)} onPause={() => setPlaying(false)} onVolumeChange={(e) => setMuted(e.currentTarget.muted)} />
        {!playing && <svg viewBox="0 0 100 100" aria-hidden><circle cx="50" cy="50" r="50" /><path d="M40 29v42l34-21z" /></svg>}
      </button>
      <i className="demo-bar" aria-hidden><i style={{ transform: `scaleX(${now / 123.23})` }} /></i>{muted && <p className="demo-mute">Sound off</p>}
    </div>
  );
}
