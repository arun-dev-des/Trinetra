#!/usr/bin/env python3
"""Turns the phone's log into one trace per question: each step, its time, and how it ended.

python3 evals/trace.py b-log.txt            every question, then totals
python3 evals/trace.py b-log.txt sunscreen  every step for one thing
python3 evals/trace.py b-log.txt --json     what the evidence page shows, 11 AM on; save it as evals/live.json

"Not seen" answers are listed at the end: label them and add the real failures to practice.json.
The log says what the app answered, not whether it was right. Keep it private: it holds what people near the phone said.
"""
import datetime, json, re, statistics, sys

LINE = re.compile(r"^\[B\] (\d+:\d+:\d+)\s(AM|PM) (\w+): (.*)")


def read(path):
    runs, run = [], None
    for raw in open(path, errors="replace"):
        m = LINE.match(raw)
        if not m:
            continue
        at = datetime.datetime.strptime(f"{m[1]} {m[2]}", "%I:%M:%S %p")
        kind, text = m[3], m[4].strip()
        if s := re.match(r'Search "(.+?)" in (\d+) ms', text):
            run = {"thing": s[1], "at": at, "steps": [f"search      {int(s[2]) / 1000:5.1f} s"], "looks": 0, "seconds": int(s[2]) / 1000, "usd": 0.0, "end": None}
            runs.append(run)
        elif run and run["end"] is None:
            if s := re.match(r"Moondream: .* at (.+)\? (\d+)% \(([\d.]+) s\)", text):
                run["looks"] += 1; run["seconds"] += float(s[3])
                run["steps"].append(f"moondream   {float(s[3]):5.1f} s  photo {s[1]}: {s[2]}% sure")
            elif s := re.match(r"Claude: (.*) in ([\d.]+) s .*\$([\d.]+)", text):
                run["seconds"] += float(s[2]); run["usd"] += float(s[3]); run["steps"].append(f"claude      {float(s[2]):5.1f} s  {s[1]}  ${s[3]}")
            elif text.startswith("Guard:") or text.startswith("Online check"):
                run["steps"].append(f"guard       {text}")
            elif kind == "said" and not text.startswith(("Let me check", "Still looking")):
                run["end"] = text; run["steps"].append(f"said        {text}")
    return [r for r in runs if r["end"]]


runs = read(sys.argv[1])
if sys.argv[2:] == ["--json"]:
    print(json.dumps([{"at": f"{r['at']:%H:%M}", "thing": r["thing"], "seconds": round(r["seconds"], 1), "photos": r["looks"], "found": "don't think I've seen" not in r["end"]} for r in runs if r["at"].hour >= 11], indent=1))
    sys.exit()
if len(sys.argv) > 2:
    for r in runs:
        if sys.argv[2].lower() in r["thing"]:
            print(f"\n{r['at']:%H:%M:%S}  {r['thing']}"); print("\n".join("  " + s for s in r["steps"]))
    sys.exit()
for r in runs:
    print(f"{r['at']:%H:%M:%S}  {r['thing'][:24]:24} {r['looks']} looks {r['seconds']:5.1f} s  ${r['usd']:.3f}  {r['end'][:70]}")
times = sorted(r["seconds"] for r in runs)
missed = [r for r in runs if "don't think I've seen" in r["end"]]
if runs:
    print(f"\n{len(runs)} questions. Seconds: median {statistics.median(times):.1f}, slowest {times[-1]:.1f}. Total cost ${sum(r['usd'] for r in runs):.3f}.")
    print("To label and add to the eval:", ", ".join(sorted({r["thing"] for r in missed})) or "none")
