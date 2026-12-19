#!/usr/bin/env python3
"""Scores "where is my ...?" answers.

python3 evals/score.py                    what we asked at the venue (venue.json), never used for tuning
python3 evals/score.py evals/practice.json  the earlier home recording, which set the 80% limit

Each case is one question with the photos the search shortlisted, best first, a human label for each photo
(there / not there / unclear), and what Moondream measured on the phone. Nothing here calls a model, so it repeats exactly.

Severity: BLOCKER = sends you to the wrong place, or claims a thing it never saw. MAJOR = says "not seen" though it was.
Pass: at least 85% right, at most 2 blockers, and every never-seen thing answered "not seen".
"""
import json, pathlib, statistics, sys

SURE = 0.80           # the app's limit, FindThingsSkill.sure
SEARCH_SECONDS = 0.1  # measured on the phone once the word model is loaded


def floor(photos):
    """Iteration 0, the simplest thing that runs: show the search's top photo, always."""
    return photos[0], 0


def checked(photos):
    """Iteration 1, the app offline: Moondream checks down the list and stops when it is sure."""
    for looks, photo in enumerate(photos, 1):
        if photo["moondream"] >= SURE:
            return photo, looks
    return None, len(photos)


def fixed(case):
    """Iteration 2: the latest answer on the phone, for the things we fixed and asked again. Recorded, not replayed."""
    return next((p for p in case["photos"] if p["photo"] == case["fixed"]["photo"]), None)


def grade(case, answer):
    if answer is None:
        return "MAJOR" if case["ever_seen"] else "right"
    return "right" if answer["label"] == "there" else "BLOCKER"


def main():
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).with_name("venue.json")
    cases = json.loads(path.read_text())["cases"]
    passed = {}
    rounds = [("Iteration 0  search only (the floor)", floor), ("Iteration 1  search + Moondream check", checked)]
    if any("fixed" in c for c in cases):
        rounds.append(("Iteration 2  after today's fixes", checked))
    for name, system in rounds:
        rows = []
        for case in cases:
            answer, looks = system(case["photos"])
            if name.startswith("Iteration 2") and "fixed" in case:
                answer = fixed(case)
            rows.append((grade(case, answer), case, answer, SEARCH_SECONDS + sum(p["seconds"] for p in case["photos"][:looks])))
        count = {g: sum(r[0] == g for r in rows) for g in ("right", "BLOCKER", "MAJOR")}
        unseen = [r for r in rows if not r[1]["ever_seen"]]
        honest = sum(r[0] == "right" for r in unseen)
        times = sorted(r[3] for r in rows)
        ok = passed[name] = count["right"] / len(rows) >= 0.85 and count["BLOCKER"] <= 2 and honest == len(unseen)
        print(f"\n{name}: {count['right']}/{len(rows)} right ({100 * count['right'] / len(rows):.0f}%)  {'PASS' if ok else 'FAIL'}")
        print(f"  blockers {count['BLOCKER']}, major {count['MAJOR']}, never-seen things admitted {honest}/{len(unseen)}")
        print(f"  seconds per question: median {statistics.median(times):.1f}, slowest {times[-1]:.1f}   cost: $0, on the phone")
        for result, case, answer, _ in rows:
            if result != "right":
                print(f"  {result:8}{case['thing']}: " + (f"showed photo {answer['photo']} ({answer['label']})" if answer else "said not seen"))
    return 0 if list(passed.values())[-1] else 1


if __name__ == "__main__":
    sys.exit(main())
