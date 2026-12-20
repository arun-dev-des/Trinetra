# Trinetra: scope

Written at 3:15 PM on 19 Dec 2026, after building had started. Scores come from `python3 evals/score.py`.

**TRACK:** To confirm. No track brief or official practice set was available when this was written.

**THE PROBLEM:** People put things down without noticing and can't recall where, so glasses that already see what they see should answer "where is my ...?" out loud.

**WHO DOES THE JOB TODAY, AND THE EVIDENCE:** Your own memory, or whoever is at home. Evidence: the builder's own daily experience, plus published figures on memory difficulty (`content/data-sources.md`). No customer interviews.

**HARD LIMITS** (ours; the track's are to confirm)

| Limit | Number | Where it is enforced |
|---|---|---|
| Sure enough to say "seen" | 80% | `FindThingsSkill.sure` |
| Photos checked per question | 6 | `SightMemory.search` |
| Photos sent online per question | 3, after the guard | `askOnline`, and again in `cloud/look.py` |
| Wait for an online answer | 8 s, then the phone takes over | `Online.look` |
| Memory kept | 7 days or 2,000 views | `SightMemory` |

**TEAM AND ROLES:** One person, AI Engineer.

**EVAL SET:** 23 things we asked the phone for at the venue, 11 AM to 3:28 PM on 19 Dec, marked by eye. None of them were used to set the 80% limit. Pass: 85% right, at most 2 blockers, every never-seen thing admitted. The pass mark was set on the earlier home test.
- Blocker: sends you to the wrong place, or claims a thing it never saw.
- Major: says "not seen" when it was.
- Asked more than once: the worst answer counts. Can't tell from the photo: counts as wrong.

**ITERATION 0, the floor:** search only, always show the top photo. **18 of 23 (78%), 5 blockers. Fails.**

**ITERATION 1:** Moondream checks the photos and may say "not seen". **19 of 23 (83%), 1 blocker. Fails**, because it now misses 3 things it did see.

**ITERATION 2, the app now:** two failures fixed and asked again. **21 of 23 (91%), 1 blocker. Passes.** Median 3.5 s, slowest 22.2 s, $0 per question. Only those two were asked again on the newest build.

**ONLINE CHECK, not proven:** Claude checks the top three and says where the thing is. Right on the keys and tablet questions from a Mac. Not scored on the full set and never run on the phone. About $0.01 to $0.02 per question, estimated.

**EARLIER TEST:** 24 questions on a home recording: 17 right with search only, 22 with the check (71% to 92%). The 80% limit was chosen on it.

**LIVE USE:** 76 questions since 11 AM, median 3.8 s (`evals/trace.py`).

**WHO DOES WHAT:** One person does it all.

**AUTONOMY**
- Runs by itself: watching while recording, searching, checking, answering.
- Asks first: erasing memory needs a spoken request and then a tap. The online check is a switch, off by default.
- Hands back to the person: when not sure, it says so and offers the closest photos.

**GUARD:** `PrivacyGuard` runs on the phone, separately from the model that answers, before any upload. It combines MobileCLIP scoring, text reading and a list of private topics. It held back all 10 frames showing an ID card, and 18 of 59 harmless ones, on the frames it was tuned on.

**LENSKART METRIC:** Right answer first time: 78% to 91% in our venue test. Business effect, such as how often people wear the glasses, is an assumption and not measured.

**COST PER TASK:** $0 offline. About $0.01 to $0.02 online (estimate at list prices).

**NOT BUILDING:** food ordering, scene description, teaching by hand, face recognition, all-day recording, any health claim.

**DEMO (5 minutes)**
1. The problem, on the live page (1 min).
2. Record the judges' own things on a table, then they ask for them (2 min).
3. Ask for something never shown. It should say it hasn't seen it (30 s).
4. Trace and failure: the evidence page (scroll down on slide 6), then `evals/score.py`, floor against now (1 min).
5. Privacy: ask for a card, or show what the guard held back (30 s).

## Known failures
- **Tablet**: sure, and wrong.
- **Tekion** bag: said "not seen", though the bag seems to be in a photo.
- **Slow when it says no:** it checks up to six photos first, 20 to 28 seconds.
- **Sunscreen**, fixed: it was in the 2:38 PM photo, but the app said "not seen" four times. It now shows the photo and says "This might be it".
- **"I forgot where was the Christmas tree?"**, fixed: it searched for the whole sentence.

## Decision log
- 20 December: "mic system" changed from unclear to right. The person who asked confirmed the speaker on the stand is what they meant. This moved all three scores up by one (before: 17, 18 and 20 of 23).
- Dropped teach mode: nobody will teach their glasses.
- Dropped the object detector, Mirage and Qwen. On 11 photos with the keys and 7 with the ID card: YOLO-World found 0 and 0, Mirage 2 and 3, Qwen2.5-VL 3B 11 and 2, Moondream 2 with a second look 11 and 6.
- Dropped food ordering and scene description: they don't serve this job.
- Claude on Bedrock instead of Moondream on a GPU: the sandbox allows no GPU machines, and Claude can also say where.
- Online off by default: privacy first, and it must work with no network.
