// The four data slides after the eye. Sources and the sums behind the chart: content/data-sources.md
const YEARS = [ // millions of Indians aged 60+: UN population (WPP 2024, medium) × LASI-DAD rates, 7.2% dementia and 17.6% mild disorder
  { year: 2026, all: 42, dementia: 12 }, { year: 2030, all: 47, dementia: 14 }, { year: 2035, all: 56, dementia: 16 }, { year: 2040, all: 64, dementia: 19 },
];
/** share: how much of the eye's ring lights up. It is the number on the slide, drawn to scale. */
export const SLIDES = [
  { share: 0.097, title: <>I’m 32.<br />I forget where I keep things.</>, lead: "My friends and family make fun of me.",
    body: <>In the US, <b>1 in 10</b> adults under 40 now reports serious trouble concentrating, remembering or deciding. Ten years earlier, it was 1 in 20.</>,
    source: "Adults aged 18–39, 9.7% in 2023 against 5.1% in 2013, self-reported. Neurology, 2025." },
  { share: 0, title: <>By 45, the decline has already started.</>, lead: "Memory and reasoning were falling in people as young as 45 to 49.",
    body: <><b>452 million</b> Indians will be 45 or older by 2030.</>,
    source: "UK study, 7,390 people tested over 10 years. BMJ, 2012. Population: UN, 2024." },
  { share: 0.248, title: <>After 60, it’s 1 in 4.</>, lead: "1 in 4 Indians over 60 lives with a memory or thinking disorder.",
    body: <>For <b>7 in 100</b>, it is already dementia.</>,
    source: "17.6% mild and 7.2% major neurocognitive disorder. LASI-DAD, national study of 4,096 people. PLOS ONE, 2024." },
  { share: 0, title: <>64 million Indians by 2040.</>, lead: "Over 60, and living with a memory or thinking disorder. Worldwide, dementia alone could reach 115 million.", body: null,
    source: "Our estimate: UN population aged 60+ (2024) × today’s rates from LASI-DAD, assuming the rates stay the same. World: Alzheimer’s Disease International, 2017." },
];

export function DataSlides({ at }: { at: number }) {
  return <>{SLIDES.map((s, i) => (
    <section key={i} className={`data${i === 3 ? " wide" : ""}`} data-on={at === i ? "" : undefined} aria-hidden={at !== i}>
      <div className="copy"><h2>{s.title}</h2>{s.lead && <p className="lead">{s.lead}</p>}{s.body && <p className="body">{s.body}</p>}</div>
      {i === 3 && <Chart />}
      <p className="source">{s.source}</p>
    </section>
  ))}</>;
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
