"use client";
// One live page: "Where's my" stays, the word and the picture change. The eye closes on one memory and opens on the next.
import { useCallback, useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { DataSlides, EYE, EyeLinks, slideAt, SLIDES, START } from "./Data.tsx";
import { createEye, type Eye } from "./eye.ts";

type Item = { word: string; slug: string; src: string | null; answer: { src: string; where: string; when: string } | null };
type Data = { lead: string; seconds: number; opening: { word: string; src: string } | null; items: Item[] };
const STATIC = process.env.NEXT_PUBLIC_STATIC === "1"; // the shared copy: plain files, no server
const GLYPHS = "abcdefghijklmnopqrstuvwxyz";

export function Present() {
  const canvas = useRef<HTMLCanvasElement>(null), word = useRef<HTMLSpanElement>(null), log = useRef<HTMLParagraphElement>(null);
  const router = useRouter();
  const eye = useRef<Eye | null>(null), data = useRef<Data | null>(null);
  const st = useRef({ i: 0, playing: true, held: 0, redo: 13, change: 0, from: "", dragging: false, real: false, open: false, slide: START, hinted: false });
  const [slide, setSlide] = useState(START); // START, EYE, then SLIDES
  const [lead, setLead] = useState("Where’s my"), [note, setNote] = useState<string | null>(null), [drag, setDrag] = useState<string | null>(null);
  const [idle, setIdle] = useState(false), [problem, setProblem] = useState<string | null>(null);
  const [walk, setWalk] = useState({ step: 0, car: false }), at = useRef(walk); // inside a slide with steps
  const noteTimer = useRef<ReturnType<typeof setTimeout>>(undefined);

  const say = useCallback((t: string, ms = 2600) => { setNote(t); clearTimeout(noteTimer.current); noteTimer.current = setTimeout(() => setNote(null), ms); }, []);
  // the opening: one real, crowded photo that waits for the presenter
  const begin = useCallback(() => {
    const d = data.current, s = st.current, at = d?.opening ? d.items.findIndex((it) => it.word === d.opening!.word) : -1; if (at < 0) return;
    Object.assign(s, { i: at, open: true, real: false, held: 0, change: 0 }); eye.current?.jump(at, "open");
  }, []);
  const apply = useCallback((d: Data) => {
    const fresh = !data.current, s = st.current; data.current = d; setLead(d.lead); setProblem(null);
    if (s.i >= d.items.length) s.i = 0;
    eye.current?.setItems(d.items.map((it) => ({ ...it, open: d.opening?.word === it.word ? d.opening : null })));
    if (fresh) begin();
  }, [begin]);
  const go = useCallback((step: number, to?: number) => {
    const d = data.current, s = st.current; if (!d?.items.length) return;
    const n = d.items.length, was = s.open, next = to ?? (was ? (step > 0 ? 0 : n - 1) : (s.i + step + n) % n); if ((next === s.i && !s.real && !was) || next >= n) return;
    s.real = s.open = false; s.from = d.items[s.i].word; s.i = next; s.held = 0; s.redo++; s.change = performance.now();
    eye.current?.go(next, to === undefined && !was ? step : 0);
  }, []);

  const set = useCallback((w: { step?: number; car?: boolean }) => setWalk(at.current = { ...at.current, ...w }), []);
  const turn = useCallback((step: number) => {
    const s = st.current; if (!data.current) return; const steps = SLIDES[s.slide]?.steps ?? 0, to = at.current.step + step;
    if (steps && Math.abs(step) === 1 && to >= 0 && to < steps) return set({ step: to });
    const next = Math.min(Math.max(s.slide + step, START), SLIDES.length - 1); if (next === s.slide) return;
    s.slide = next; s.real = s.open = false; s.held = 0; const pic = data.current.items.findIndex((it) => it.word === SLIDES[next]?.picture); if (pic >= 0) s.i = pic;
    s.from = data.current.items[s.i].word; s.change = performance.now(); setSlide(next); set({ step: step === -1 ? (SLIDES[next]?.steps ?? 1) - 1 : 0, car: false });
    history.replaceState(history.state, "", next === START ? location.pathname : `#${next + 2}`); setNote(null);
    if (next === EYE && !s.hinted) { s.hinted = true; say("← →: slides    ↑ ↓: change object    Space: pause    A: real photo    F: full screen", 5000); }
    eye.current?.go(s.i, 0, next < 0 ? "" : `n${next + 3}`);
  }, [set, say]);

  // A: the same question, answered by the photo the camera really took. Waits there until you move on.
  const answer = useCallback(() => {
    const s = st.current, it = data.current?.items[s.i]; if (!it || s.slide !== EYE) return;
    if (!it.answer) return say(`No real photo for ${it.word} yet`);
    s.real = !s.real; s.held = 0; s.from = it.word; s.change = performance.now(); s.open = false; eye.current?.go(s.i, 0, s.real ? "real" : "");
  }, [say]);

  useEffect(() => {
    const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
    try { eye.current = createEye(canvas.current!, calm); } catch (e) { setProblem((e as Error).message); return; }
    let on = true, raf = 0, last = performance.now(), known = "";
    const load = async () => {
      try {
        const r = await fetch(STATIC ? "/present.json" : "/api/present", { cache: "no-store" }), d = await r.json(); if (!on) return;
        if (!r.ok) return setProblem(d.message);
        const key = JSON.stringify(d); if (key !== known) { const first = !known; known = key; apply(d); const n = Number(location.hash.slice(1)); if (first && n > 0) turn(n - 2 - st.current.slide); } // #5 opens slide 5; #1 is the eye
      } catch { /* the server is restarting; keep showing what we have */ }
    };
    load(); const poll = STATIC ? undefined : setInterval(load, 2500); // pictures added to the folder show up by themselves

    const frame = (now: number) => {
      raf = requestAnimationFrame(frame);
      const dt = Math.min(now - last, 100) / 1000, d = data.current, s = st.current; last = now; if (!d?.items.length || !word.current) return;
      const total = Math.max(d.seconds, 2); if (s.playing && s.slide === EYE && !s.real && !s.open && !s.dragging && !document.hidden) s.held += dt;
      if (s.held >= total) go(1);
      const grown = calm ? 1 : Math.min(Math.max((now - s.change) / 1000 - .9, 0) / 1.3, 1);
      eye.current!.draw(now / 1000, dt, s.slide === EYE ? Math.min(s.held / total, 1) : (slideAt(s.slide)?.share ?? 0) * (1 - (1 - grown) ** 3));
      const t = s.change ? (now - s.change) / 1000 : 9, target = d.items[s.i].word + "?", old = s.from + "?"; let text = target;
      const same = s.from === d.items[s.i].word, found = s.real ? d.items[s.i].answer : null;
      if (same) text = target;
      else if (!calm && t < .3) text = old.slice(0, Math.ceil(old.length * (1 - t / .3))) || "\u00a0";
      else if (!calm && t < 1.15) { const done = ((t - .3) / .85) * (target.length + 1); text = [...target].slice(0, Math.ceil(done + 2)).map((c, k) => (k < done - 1 || /[^a-z]/i.test(c) ? c : GLYPHS[(Math.floor(now / 45) * 7 + k * 11) % 26])).join(""); }
      const w = word.current!; if (w.textContent !== text) w.textContent = text;
      const busy = t < 1.3 ? Math.sin(Math.min(t / 1.3, 1) * Math.PI) : 0; w.style.setProperty("--split", calm ? "0" : (busy * 7 + .6).toFixed(2));
      const fit = s.i + target; if (w.dataset.fit !== fit && t > 1.15) { w.dataset.fit = fit; w.style.fontSize = ""; const max = innerWidth && 560 * Math.min(innerWidth / 1920, innerHeight / 1080); const range = document.createRange(); range.selectNodeContents(w); const wide = range.getBoundingClientRect().width; if (wide > max) w.style.fontSize = `${(max / wide).toFixed(3)}em`; }
      const base = 31937 - s.redo * 173, spin = t < 1.2 ? Math.floor((1.2 - t) * 997) : 0, c = (((base + spin * 7) % 86400) + 86400) % 86400;
      const p2 = (v: number) => String(v).padStart(2, "0"); const line = found ? (t < .8 && !calm ? "\u00a0" : `${found.where}\n${found.when}`) : `${p2(Math.floor(c / 3600))}:${p2(Math.floor(c / 60) % 60)}:${p2(c % 60)}`;
      const l = log.current!; if (l.textContent !== line) l.textContent = line; l.classList.toggle("found", !!found);
    };
    raf = requestAnimationFrame(frame);

    let quiet: ReturnType<typeof setTimeout>;
    const wake = () => { setIdle(false); clearTimeout(quiet); quiet = setTimeout(() => setIdle(true), 2200); }; wake();
    const move = (e: PointerEvent) => { wake(); eye.current?.look((e.clientX / innerWidth) * 2 - 1, (e.clientY / innerHeight) * 2 - 1); };
    const key = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || ((e.key === "Enter" || e.key === " ") && (e.target as HTMLElement).closest?.("a, button"))) return;
      if (SLIDES[st.current.slide]?.own && ["ArrowUp", "ArrowDown", " "].includes(e.key)) return;
      if (["ArrowRight", "PageDown", "Enter"].includes(e.key)) turn(1);
      else if (["ArrowLeft", "PageUp"].includes(e.key)) turn(-1);
      else if (e.key === "Home" || e.key === "0") turn(-99);
      else if (["ArrowUp", "ArrowDown"].includes(e.key)) { if (st.current.slide === EYE) go(e.key === "ArrowDown" ? 1 : -1); }
      else if (e.key === " ") { st.current.playing = !st.current.playing; say(st.current.playing ? "Playing" : "Paused", 900); }
      else if (e.key.toLowerCase() === "a") answer();
      else if (e.key.toLowerCase() === "e") { const to = SLIDES[st.current.slide]?.evidence; if (to) router.push(to); }
      else if (e.key.toLowerCase() === "c") { if (SLIDES[st.current.slide]?.steps) set({ car: !at.current.car }); }
      else if (e.key.toLowerCase() === "f") { if (document.fullscreenElement) document.exitFullscreen(); else document.documentElement.requestFullscreen(); }
      else if (/^[1-9]$/.test(e.key)) { if (st.current.slide === EYE) go(0, Number(e.key) - 1); }
      else return; e.preventDefault();
    };
    // scrolling down on a slide with evidence opens its page, like the button
    let pull = 0, wheeled = 0, left = false; SLIDES.forEach((s) => s.evidence && router.prefetch(s.evidence));
    const wheel = (e: WheelEvent) => {
      const to = SLIDES[st.current.slide]?.evidence, now = performance.now(); if (!to || left || e.ctrlKey) return;
      pull = now - wheeled > 250 || e.deltaY < 0 ? Math.max(e.deltaY, 0) : pull + e.deltaY; wheeled = now; if (pull >= 60) { left = true; router.push(to); }
    };
    addEventListener("pointermove", move); addEventListener("keydown", key); addEventListener("wheel", wheel, { passive: true });
    (window as unknown as { present: unknown }).present = { go, freeze: (i: number, t: number) => { st.current.playing = false; eye.current?.freeze(i, t); } };
    return () => { on = false; cancelAnimationFrame(raf); clearInterval(poll); clearTimeout(quiet); removeEventListener("pointermove", move); removeEventListener("keydown", key); removeEventListener("wheel", wheel); eye.current?.destroy(); eye.current = null; };
  }, [apply, go, turn, set, say, answer, router]);

  const over = (e: React.DragEvent) => { if (STATIC || !e.dataTransfer.types.includes("Files")) return; e.preventDefault(); e.dataTransfer.dropEffect = "copy"; const d = data.current; if (!st.current.dragging && d && st.current.slide === EYE) { st.current.dragging = true; setDrag(d.items[st.current.i].word); } };
  const out = () => { st.current.dragging = false; setDrag(null); };
  const drop = async (e: React.DragEvent) => {
    e.preventDefault(); const f = e.dataTransfer.files[0], item = data.current?.items[st.current.i]; out(); if (STATIC || !f || !item || st.current.slide !== EYE) return;
    const fd = new FormData(); fd.append("file", f); fd.append("slug", item.slug); st.current.held = 0;
    try { const r = await fetch("/api/present", { method: "POST", body: fd }), d = await r.json(); if (!r.ok) return say(d.message); apply(d); say(`Picture set for ${item.word}`); }
    catch { say("That picture didn’t save. Is npm run dev still running?", 5000); }
  };

  return (
    <main className={`present${idle ? " idle" : ""}`} onDragOver={over} onDragLeave={(e) => { if (!e.relatedTarget) out(); }} onDrop={drop} onClick={() => turn(1)}>
      <canvas ref={canvas} data-quiet={slideAt(slide)?.chart ? "" : undefined} aria-hidden />
      <div className="stage">
        <DataSlides at={slide} walk={{ ...walk, set }} />
        <h1 data-off={slide !== EYE ? "" : undefined}><span>{lead}</span><span className="word" ref={word}>&nbsp;</span></h1>
        <p className="log" data-off={slide !== EYE ? "" : undefined} ref={log} style={{ whiteSpace: "pre-line" }} aria-hidden />
        <EyeLinks on={slide === EYE} />
      </div>
      <div className="note" data-off={note || problem ? undefined : ""} role="status">{problem ?? note ?? "\u00a0"}</div>
      {drag && <div className="drop">Drop to use for “{drag}”</div>}
    </main>
  );
}
