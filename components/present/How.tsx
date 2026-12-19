// How one question travels: five steps, two real questions from the phone log of 19 December. → moves a step, C switches the question.
export type Walk = { step: number; car: boolean; set: (w: { step?: number; car?: boolean }) => void; on: boolean };
export const STEPS = 5;

type Ask = { thing: string; a: string; photos: [src: string, match: number, yes?: number][]; search: string; check: string; total: string; said: string; photo?: string };
const HELMET: Ask = { thing: "helmet", a: "a helmet", search: "0.1 seconds", check: "3.8 seconds, 1 photo", total: "About 4 seconds in all", said: "Helmet: seen 6 minutes ago.", photo: "130453_706",
  photos: [["130453_706", .181, 95], ["125141_904", .156], ["130337_734", .150], ["130335_568", .149], ["125158_131", .135], ["130452_369", .134]] };
const CAR: Ask = { thing: "car", a: "a car", search: "0.1 seconds", check: "22 seconds, 6 photos", total: "About 22 seconds in all", said: "I don’t think I’ve seen a car.",
  photos: [["130337_734", .108, 6], ["130453_706", .105, 15], ["122841_728", .100, 2], ["131741_059", .099, 20], ["130452_369", .095, 5], ["122840_664", .094, 2]] };
const src = (p: string) => `/evidence/${p}.jpg`;

// Drawn, not measured: the real lists are 512 numbers long
const Numbers = () => <span className="how-numbers" aria-hidden>{Array.from({ length: 40 }, (_, i) => <i key={i} style={{ height: `${Math.round(18 + 78 * Math.abs(Math.sin(i * 2.3) * Math.cos(i * .7)))}%` }} />)}</span>;
const Arrow = () => <svg className="how-arrow" viewBox="0 0 90 30" aria-hidden><path d="M0 15H84M70 3l14 12-14 12" /></svg>;

export function How({ step, car, set, on }: Walk) {
  const q = car ? CAR : HELMET, tab = on ? 0 : -1;
  const press = (w: { step?: number; car?: boolean }) => (e: React.MouseEvent<HTMLButtonElement>) => { e.stopPropagation(); if (e.detail) e.currentTarget.blur(); set(w); };
  const rail = [["Memory", "later"], ["You ask", `“${q.thing}”`], ["MobileCLIP", "6 photos"], ["Moondream", car ? "0 photos" : "1 photo"], ["Answer", ""]];
  const text = [
    <>As you walk, the app keeps photos. <b>MobileCLIP turns each one into numbers</b> that describe what’s in it.</>,
    <>Apple’s speech turns your voice into text. <b>The app keeps the thing you asked for.</b></>,
    <>It turns “{q.thing}” into numbers too, then <b>picks the 6 photos with the closest numbers.</b></>,
    <>It looks at one photo at a time: is there {q.a}? <b>It needs to be at least 80% sure.</b></>,
    car ? <>Moondream said no to all six, so <b>the app doesn’t guess.</b></> : <>The app shows the photo Moondream was sure about, and <b>says when it was taken.</b></>,
  ][step], time = ["Before you ask", "As you talk", q.search, q.check, q.total][step];
  return (
    <div className="how">
      <div className="how-pick" role="group" aria-label="Question">
        {[false, true].map((c) => <button key={String(c)} tabIndex={tab} aria-pressed={car === c} onClick={press({ car: c })}>{c ? "Car, never there" : "Helmet, found"}</button>)}<kbd>C</kbd>
      </div>
      <ol className="how-rail">{rail.map(([name, pass], i) => (
        <li key={name} data-done={i < step ? "" : undefined}>
          <button tabIndex={tab} aria-current={i === step ? "step" : undefined} onClick={press({ step: i })}>{name}</button>
          {pass && <span className="how-pass"><span>{pass}</span><Arrow /></span>}
        </li>))}</ol>
      <div className="how-panel">
        <div className="how-text"><p>{text}</p><p className="how-time">{time}</p></div>
        <div className="how-show" key={step === 3 ? `2${car}` : `${step}${car}`}>
          {step === 0 && <><img src={src("130453_706")} alt="A photo the app kept, with a helmet in it" /><Arrow /><span><Numbers /><span className="how-label">A list of numbers for this photo</span></span></>}
          {step === 1 && <><span className="how-say">“Where is my {q.thing}?”</span><Arrow /><span className="how-word">{q.thing}</span></>}
          {(step === 2 || step === 3) && <ul className="how-photos">{q.photos.map(([p, match, yes], i) => (
            <li key={p} className={step === 2 ? "" : yes === undefined ? "skip" : yes >= 80 ? "yes" : "no"} style={{ "--i": i } as React.CSSProperties}>
              <img src={src(p)} alt="" /><span key={step}>{step === 2 ? `Match ${match.toFixed(2)}` : yes === undefined ? "Not needed" : `${yes >= 80 ? "Yes" : "No"}, ${yes}%`}</span>
            </li>))}</ul>}
          {step === 4 && <>{q.photo && <img src={src(q.photo)} alt="The photo with the helmet" />}<span className="how-say">“{q.said}”</span></>}
        </div>
      </div>
    </div>
  );
}
