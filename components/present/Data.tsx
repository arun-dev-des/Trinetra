// The page opens on the Black Mirror episode. Then the eye, and the slides after it: one on the problem, one on what we are building, one with two real walks, one on how a question travels, one on the result, one on what it costs, one with the links. Sources and sums: content/data-sources.md
import Link from "next/link";
import { Demo } from "./Demo.tsx";
import { RESULT, Results } from "./Results.tsx";
import { Walks } from "./Walks.tsx";
import { How, STEPS, type Walk } from "./How.tsx";

/** share: how much of the eye's ring lights up. It is the number on the slide, drawn to scale. chart: fills the slide, and the eye dims. picture: the object to show in the eye. evidence: the page that proves it (the button, E or scrolling down opens it). steps: → walks through these before the next slide. own: the slide uses ↑ ↓ and Space itself. */
type Slide = { share: number; title: React.ReactNode; lead?: string; body?: React.ReactNode; source: string; picture?: string; evidence?: string; chart?: (w: Walk) => React.ReactNode; steps?: number; own?: boolean };
/** Where the page opens, before the eye. */
const COVER: Slide = { share: 0, title: <>Black Mirror</>, lead: "“The Entire History of You”, Season 1, Episode 3.", chart: Mirror,
    source: "Images: Black Mirror, “The Entire History of You”, written by Jesse Armstrong. First shown on Channel 4, 18 December 2011." };
export const SLIDES: Slide[] = [
  { share: 0, title: <>I’m 32. I forget where I keep things.</>, lead: "My friends and family make fun of me. But it isn’t only me, and it gets serious with age.", chart: Ages,
    source: "32: US adults aged 18–39, 9.7% in 2023 against 5.1% in 2013, self-reported. Neurology, 2025. 45: UK study, 7,390 people over 10 years. BMJ, 2012; population, UN, 2024. 60: 17.6% mild and 7.2% major neurocognitive disorder. LASI-DAD, 4,096 people. PLOS ONE, 2024." },
  { share: 0, title: <>I built a 3rd eye.</>, lead: "Trinetra remembers where I left things. Made for glasses like B by Lenskart, on an iPhone today.", chart: Demo, own: true,
    source: "Screen recording of the app on an iPhone, 20 December, 5:41 PM. Edited for length. Faces are hidden." },
  { share: 0, title: <>I walked around. Then I asked.</>, lead: "Two real walks at this venue, and what Trinetra said when I asked about them.", chart: Walks, own: true,
    source: "Phone log, 19 December. The percentage is how sure Moondream was, then the time it took. Marked by us. “Mic system” is the speaker on a stand. In walk 2, “Christmas tree” was missed on the first try, then found with its photo from walk 1." },
  { share: 0, picture: "keys", title: <>What happens when I ask.</>, chart: How, steps: STEPS,
    source: "Two real questions from the phone log, 19 December, 1:11 PM and 1:56 PM. The bars are only a drawing of the numbers. After its check, Moondream gives a score for “yes”: 80% or more counts." },
  { share: 0, picture: "keys", evidence: "/evidence?from=6", title: RESULT.title, lead: `I asked for ${RESULT.of} things here, and it got ${RESULT.now} right. A second model checks each photo, and can say no.`, chart: Results, own: true,
    source: `23 things we asked for at this venue, on an iPhone 15, marked by us. The check alone got ${RESULT.checked}; fixing two failures the same day made it ${RESULT.now}. 76 questions in all, 11 AM to 3:28 PM: half took under 4 seconds, and no photos were sent online.` },
  { share: 0, title: <>$0 for each question.</>, lead: "Every model runs on the phone, so there’s no server or AI bill when you ask.", chart: Cost,
    source: "Measured on an iPhone 15. Not counted: battery, storage and the one-time download. MobileCLIP2 is licensed for research only: to sell this, we’d need a licence or another search model." },
  { share: 0, title: <>Try it yourself.</>, lead: "Open these slides, or get the code and put the app on your iPhone.", chart: Links,
    source: "To install the app you need a Mac with Xcode 26 and an iPhone on iOS 17 or later. The steps are in the GitLab README." },
];

/** The order: the cover is -2, the eye is -1, then SLIDES from 0. In the address the eye is #1 and SLIDES start at #2. */
export const START = -2, EYE = -1;
export const slideAt = (n: number): Slide | undefined => (n === START ? COVER : SLIDES[n]);

export function DataSlides({ at, walk }: { at: number; walk: Omit<Walk, "on"> }) {
  return <>{[COVER, ...SLIDES].map((s, k) => { const i = k ? k - 1 : START; return (
    <section key={i} className={`data${s.chart ? " wide" : ""}`} data-on={at === i ? "" : undefined} aria-hidden={at !== i}>
      <div className="copy"><h2>{s.title}</h2>{s.lead && <p className="lead">{s.lead}</p>}{s.body && <p className="body">{s.body}</p>}
        {s.evidence && <Link className="proof" href={s.evidence} tabIndex={at === i ? 0 : -1} onClick={(e) => e.stopPropagation()}>See all evidence <kbd>E</kbd></Link>}</div>
      {s.chart && <s.chart {...walk} on={at === i} />}
      <p className="source">{s.source}</p>
    </section>
  ); })}</>;
}

const LINKS = [
  { name: "Vercel", what: "The live slides and evidence", at: "trinetra-jade.vercel.app", qr: "/links/vercel.svg" },
  { name: "GitLab", what: "The code and iPhone app guide", at: "gitlab.com/arun.dev.des/Trinetra", qr: "/links/gitlab.svg" },
];
/** Opens in a new tab, so the slides stay where they are. Lets go of the focus, so Enter and Space work on the slides again. */
const out = (on: boolean) => ({ target: "_blank", rel: "noreferrer", tabIndex: on ? 0 : -1, onClick: (e: React.MouseEvent<HTMLElement>) => { e.stopPropagation(); e.currentTarget.blur(); } });

function Links({ on }: Walk) {
  return <ul className="links">{LINKS.map((l) => <li key={l.name}><a href={`https://${l.at}`} {...out(on)}>
    <img src={l.qr} alt="" /><span><b>{l.name}</b><span>{l.what}</span><u>{l.at}</u></span></a></li>)}</ul>;
}

/** The same links, small, under the eye's question. */
export function EyeLinks({ on }: { on: boolean }) {
  return <p className="eye-links" data-off={on ? undefined : ""} aria-hidden={!on}>{LINKS.map((l) => <a key={l.name} href={`https://${l.at}`} {...out(on)}><b>{l.name}</b> <u>{l.at}</u></a>)}</p>;
}

const AGES = [
  { age: 32, fact: <><b>1 in 10</b> adults under 40 report serious trouble concentrating, remembering or deciding.</>, more: "Ten years earlier, it was 1 in 20. (US)" },
  { age: 45, fact: <>Memory and reasoning have <b>already started to fall.</b></>, more: "452 million Indians will be 45 or older by 2030." },
  { age: 60, fact: <><b>1 in 4</b> Indians over 60 lives with a memory or thinking disorder.</>, more: "For 7 in 100, it is already dementia." },
];

function Ages() {
  return <ol className="ages">{AGES.map((a) => <li key={a.age}><strong>{a.age}</strong><i /><p>{a.fact}</p><p className="more">{a.more}</p></li>)}</ol>;
}

function Mirror() {
  return <div className="mirror">
    <div className="stills"><img src="/black-mirror/eyes.jpg" alt="A man with clouded eyes, beside the memory ring he is seeing" /><img src="/black-mirror/album.jpg" alt="The memory ring open on an album, with a strip of past moments" /><img src="/black-mirror/today.jpg" alt="The memory ring open on today" /></div>
    <p>In the future, people have a chip in their head that records everything in their life.</p>
    <p>They can replay any memory, and it’s common. Almost everyone has one.</p>
    <p><b>This project is a primitive form of it, for Lenskart’s B glasses.<br />It acts as a third eye, Trinetra.</b></p>
  </div>;
}

// One dot per thing, from evals/score.py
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

