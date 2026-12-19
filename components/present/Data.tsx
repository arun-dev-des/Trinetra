// The slides after the eye: two on the problem, one on what we are building, one on the models we tried, one on how a question travels, one on the result, one on what it costs. Sources and sums: content/data-sources.md
import Link from "next/link";
import { How, STEPS, type Walk } from "./How.tsx";

const YEARS = [ // millions of Indians aged 60+: UN population (WPP 2024, medium) × LASI-DAD rates, 7.2% dementia and 17.6% mild disorder
  { year: 2026, all: 42, dementia: 12 }, { year: 2030, all: 47, dementia: 14 }, { year: 2035, all: 56, dementia: 16 }, { year: 2040, all: 64, dementia: 19 },
];
/** share: how much of the eye's ring lights up. It is the number on the slide, drawn to scale. chart: fills the slide, and the eye dims. picture: the object to show in the eye. evidence: the page that proves it (the button, E or scrolling down opens it). steps: → walks through these before the next slide. */
type Slide = { share: number; title: React.ReactNode; lead?: string; body?: React.ReactNode; source: string; picture?: string; evidence?: string; chart?: (w: Walk) => React.ReactNode; steps?: number };
export const SLIDES: Slide[] = [
  { share: 0, title: <>I’m 32. I forget where I keep things.</>, lead: "My friends and family make fun of me. But it isn’t only me, and it gets serious with age.", chart: Ages,
    source: "32: US adults aged 18–39, 9.7% in 2023 against 5.1% in 2013, self-reported. Neurology, 2025. 45: UK study, 7,390 people over 10 years. BMJ, 2012; population, UN, 2024. 60: 17.6% mild and 7.2% major neurocognitive disorder. LASI-DAD, 4,096 people. PLOS ONE, 2024." },
  { share: 0, title: <>64 million Indians by 2040.</>, lead: "Over 60, and living with a memory or thinking disorder. Worldwide, dementia alone could reach 115 million.", chart: Chart,
    source: "Our estimate: UN population aged 60+ (2024) × today’s rates from LASI-DAD, assuming the rates stay the same. World: Alzheimer’s Disease International, 2017." },
  { share: 0, title: <>So I’m building a third eye.</>, lead: "Trinetra remembers where I left things. Made for glasses like B by Lenskart, on an iPhone today.", chart: Idea,
    source: "A real question and answer from today, 19 December, 2:22 PM. Photos taken by the app at this venue, with faces covered." },
  { share: 0, title: <>YOLO found my keys 0 times out of 11.</>, lead: "It needs a model that can spot my things. Moondream was the first to find both keys and ID card.", chart: Tried,
    source: "Tested on a Mac with our own recording, 18 December: 11 photos with the keys, 7 with the card. YOLO-World small, Mirage, Qwen2.5-VL 3B and Moondream 2. Moondream looked twice at each find. One small test, in one room." },
  { share: 0, picture: "keys", title: <>What happens when I ask.</>, chart: How, steps: STEPS,
    source: "Two real questions from the phone log, 19 December, 1:11 PM and 1:56 PM. The bars are only a drawing of the numbers. After its check, Moondream gives a score for “yes”: 80% or more counts." },
  { share: 0, picture: "keys", evidence: "/evidence?from=6", title: <>From 74% right to 87%.</>, lead: "The first version always showed its best guess. Now a second model checks it first, and can say no.", chart: Score,
    source: "Score: 23 things we asked for at this venue, on an iPhone 15, marked by eye. The check alone got 18; fixing two failures today made it 20. Questions: phone log, 11 AM to 3:28 PM. Median 3.8 seconds, slowest 27.7." },
  { share: 0, title: <>$0 for each question.</>, lead: "Every model runs on the phone, so there’s no server or AI bill when you ask.", chart: Cost,
    source: "Measured on an iPhone 15. Not counted: battery, storage and the one-time download. MobileCLIP2 is licensed for research only: to sell this, we’d need a licence or another search model." },
];

export function DataSlides({ at, walk }: { at: number; walk: Omit<Walk, "on"> }) {
  return <>{SLIDES.map((s, i) => (
    <section key={i} className={`data${s.chart ? " wide" : ""}`} data-on={at === i ? "" : undefined} aria-hidden={at !== i}>
      <div className="copy"><h2>{s.title}</h2>{s.lead && <p className="lead">{s.lead}</p>}{s.body && <p className="body">{s.body}</p>}
        {s.evidence && <Link className="proof" href={s.evidence} tabIndex={at === i ? 0 : -1} onClick={(e) => e.stopPropagation()}>See the evidence <kbd>E</kbd></Link>}</div>
      {s.chart && <s.chart {...walk} on={at === i} />}
      <p className="source">{s.source}</p>
    </section>
  ))}</>;
}

const AGES = [
  { age: 32, fact: <><b>1 in 10</b> adults under 40 report serious trouble concentrating, remembering or deciding.</>, more: "Ten years earlier, it was 1 in 20. (US)" },
  { age: 45, fact: <>Memory and reasoning have <b>already started to fall.</b></>, more: "452 million Indians will be 45 or older by 2030." },
  { age: 60, fact: <><b>1 in 4</b> Indians over 60 lives with a memory or thinking disorder.</>, more: "For 7 in 100, it is already dementia." },
];

function Ages() {
  return <ol className="ages">{AGES.map((a) => <li key={a.age}><strong>{a.age}</strong><i /><p>{a.fact}</p><p className="more">{a.more}</p></li>)}</ol>;
}

function Chart() {
  const W = 1728, base = 560, k = 7.4, x = (y: number) => 130 + ((y - 2026) / 14) * 1080, bw = 168;
  return (
    <svg className="chart" viewBox={`0 0 ${W} 640`} role="img" aria-label="Indians over 60 with a memory or thinking disorder, in millions: 42 in 2026, 47 in 2030, 56 in 2035, 64 in 2040. Of these, dementia: 12, 14, 16 and 19.">
      <line x1={20} x2={x(2040) + bw / 2 + 20} y1={base} y2={base} className="axis" />
      {YEARS.map((d, i) => <g key={d.year}>
        <g className="bar" style={{ transitionDelay: `${0.25 + i * 0.18}s` }}>
          <rect x={x(d.year) - bw / 2} y={base - d.all * k} width={bw} height={(d.all - d.dementia) * k - 4} className="mild" />
          <rect x={x(d.year) - bw / 2} y={base - d.dementia * k} width={bw} height={d.dementia * k} className="dementia" />
        </g>
        <g className="label" style={{ transitionDelay: `${0.7 + i * 0.18}s` }}>
          <text x={x(d.year)} y={base - d.all * k - 18} className="total">{d.all}M</text>
          <text x={x(d.year)} y={base - (d.dementia * k) / 2 + 12} className="in">{d.dementia}M</text>
        </g>
        <text x={x(d.year)} y={base + 48} className="year">{d.year}</text>
      </g>)}
      <g className="label key" style={{ transitionDelay: "1.4s" }}>
        <text x={x(2040) + bw / 2 + 36} y={base - 42 * k + 8}>Mild memory or</text><text x={x(2040) + bw / 2 + 36} y={base - 42 * k + 46}>thinking disorder</text>
        <text x={x(2040) + bw / 2 + 36} y={base - 9.5 * k + 12} className="strong">Dementia</text>
      </g>
    </svg>
  );
}

// One dot per thing, from evals/score.py
const ASKED = 23, SCORES = [{ name: "Search only", right: 17, wrong: "6 sent me to the wrong place" }, { name: "Trinetra now", right: 20, wrong: "3 wrong: tablet, mic system and a Tekion bag" }];

function Score() {
  return (
    <><svg className="chart score" viewBox="0 0 1728 640" role="img" aria-label="Of 23 things, search only got 17 right, 74%. Trinetra now gets 20 right, 87%.">
      {SCORES.map((s, r) => { const y = 110 + r * 235; return <g key={s.name}>
        <text x={0} y={y - 62} className="name">{s.name}</text>
        {Array.from({ length: ASKED }, (_, i) => <circle key={i} cx={24 + i * 56} cy={y} r={20} className={i < s.right ? "right" : "wrong"} style={{ transitionDelay: `${0.5 + r * 0.6 + i * 0.02}s` }} />)}
        <text x={1728} y={y + 34} className="pct">{Math.round((s.right / ASKED) * 100)}%</text>
        <text x={0} y={y + 74} className="miss"><tspan className="strong">{s.right} of {ASKED} right.</tspan> {s.wrong}</text>
      </g>; })}
    </svg>
      <ul className="live">{[["76", "real questions asked today"], ["Half", "answered in under 4 seconds"], ["0", "photos sent online"]].map(([n, t]) => <li key={t}><strong>{n}</strong>{t}</li>)}</ul></>
  );
}

// Sizes are the files on the phone; times are medians from the phone log. See content/data-sources.md
const MODELS = [
  ["Hears and speaks", "Apple speech and voice", "Built into iOS", "As you talk", "$0"],
  ["Finds the photo", "MobileCLIP2-S0", "83 MB", "0.1 s", "$0"],
  ["Checks the photo", "Moondream 2", "1.74 GB", "3.4 s a photo", "$0"],
  ["Whole answer", "All on the phone", "1.8 GB", "3.8 s", "$0"],
];

function Cost() {
  return (
    <div className="cost">
      <table><thead><tr>{["Job", "Model", "Size", "Time", "Cost per question"].map((h) => <th key={h}>{h}</th>)}</tr></thead>
        <tbody>{MODELS.map((m, i) => <tr key={m[0]} className={i === 3 ? "total" : ""}>{m.map((v, k) => <td key={k}>{v}</td>)}</tr>)}</tbody></table>
      <p><b>10 questions a day for a month:</b> still $0.</p>
    </div>
  );
}

// The model test of 18 December: photos found, out of 11 with the keys and 7 with the card
const TRIED = [
  { name: "YOLO", keys: 0, card: 0, said: "Called my watch “keys”" },
  { name: "Mirage", keys: 2, card: 3, said: "Called the keys a “cable”" },
  { name: "Qwen", keys: 11, card: 2, said: "Called a keyboard “keys”" },
  { name: "Moondream", keys: 11, card: 6, said: "One doubtful “keys”" },
];
const Found = ({ n, of }: { n: number; of: number }) => <span className="found">{Array.from({ length: of }, (_, i) => <i key={i} className={i < n ? "yes" : ""} />)}<b>{n} of {of}</b></span>;

function Tried() {
  return (
    <div className="cost tried"><table><thead><tr>{["Model", "Found the keys", "Found the ID card", "Its mistake"].map((h) => <th key={h}>{h}</th>)}</tr></thead>
      <tbody>{TRIED.map((m, i) => <tr key={m.name} className={i === 3 ? "total" : ""}><td>{m.name}</td><td><Found n={m.keys} of={11} /></td><td><Found n={m.card} of={7} /></td><td>{m.said}</td></tr>)}</tbody></table>
      <div className="why">
        <p><b>Why YOLO failed</b>It can only pick from a fixed list of words.</p>
        <p><b>Why Moondream worked</b>You can ask it a question about the photo.</p>
        <p><b>How we use it now</b>MobileCLIP picks the photos. Moondream checks them.</p>
      </div></div>
  );
}

function Idea() {
  return (
    <div className="idea">
      <div><div className="idea-show">{["131614_657", "134410_867", "142013_499"].map((p) => <img key={p} src={`/evidence/${p}.jpg`} alt="" />)}</div><p><b>It sees</b>The camera keeps photos as I go about my day.</p></div>
      <div><div className="idea-show"><span className="idea-say">“Where is my camera?”</span></div><p><b>I ask</b>Out loud, in my own words.</p></div>
      <div><div className="idea-show"><span className="idea-photo"><img src="/evidence/142013_499.jpg" alt="My camera on the meeting room table" /><i /></span><span className="idea-say small">“Camera: seen 2 minutes ago.”</span></div><p><b>It answers</b>With the photo, so I know where to look.</p></div>
    </div>
  );
}
