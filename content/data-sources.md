# Sources for the data slides (checked 19 Dec 2026)

| Slide | Claim | Source |
|---|---|---|
| 32 | 5.1% (2013) to 9.7% (2023) of US adults 18–39 report serious difficulty concentrating, remembering or making decisions. Self-reported, not a diagnosis. US only. | Neurology 2025; https://www.aan.com/PressRoom/Home/PressRelease/5286 |
| 45 | All scores except vocabulary declined over 10 years in every age group, starting with 45–49. 5,198 men and 2,192 women, UK. | BMJ 2012;344:d7622; https://pubmed.ncbi.nlm.nih.gov/22223828/ |
| 45 | India aged 45+: 451.6M (2030), 514.9M (2035), 578.1M (2040) | UN World Population Prospects 2024, medium variant |
| 60 | 17.6% mild + 7.2% major neurocognitive disorder = 24.8% of Indians 60+ | https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0297220 |
| 2040 | India aged 60+: 167.9M (2026), 191.5M (2030), 224.0M (2035), 259.9M (2040) | UN World Population Prospects 2024, medium variant |
| 2040 | World, dementia: 82M (2030), 97M (2035), 115M (2040) | https://www.alzint.org/resource/numbers-of-people-with-dementia-worldwide |

**The 2040 chart is no longer in the deck.** It was our estimate, not a published forecast: population × 24.8% (all) and × 7.2% (dementia), rates held constant.
2026: 41.6 / 12.1 · 2030: 47.5 / 13.8 · 2035: 55.6 / 16.1 · 2040: 64.5 / 18.7 (millions).
Cross-check: a published projection has 16.9M Indians with dementia in 2036; this method gives 16.6M.

Not used: "2.5 days a year looking for lost things" (sponsored by a tracker company, could not be confirmed at the source).

## The result slides
- **78% to 91%:** `python3 evals/score.py`. 18 and 21 of 23 things asked for at the venue on 19 Dec 2026, 11 AM to 3:28 PM. The check alone got 19; two failures were fixed the same day and asked again. Marked by eye; "mic system" was confirmed on 20 December by the person who asked (before that: 17, 18 and 20).
- **76 questions:** `python3 evals/trace.py <phone log> --json`. Median 3.8 s, slowest 27.7 s, no online calls.
- **Evidence page:** works out its numbers from `evals/venue.json` with the same rules as `score.py`. The earlier home test (`evals/practice.json`, 71% to 92%) set the 80% limit; only its numbers are shown.

## The cost slide
- **Sizes:** MobileCLIP2-S0 22 MB for photos and 61 MB for words (`ios/BSimulator/Models`). Moondream 2: 877 MB for text and 868 MB for vision, on the phone.
- **Times:** medians from the phone log, 19 Dec 2026. Search 104 ms (80 searches), Moondream 3.4 s a photo (129 photos), whole answer 3.8 s (76 questions since 11 AM). While recording, MobileCLIP takes about 0.13 s a photo.
- **Online check (not on the slide):** $0.009 to $0.021 and 2.4 to 7.1 s, from 7 calls made on a Mac. $4 in and $20 out per million tokens. 300 questions a month is $2.70 to $6.30. Never run on the phone.
- **Licences:** Moondream 2 is Apache 2.0. MobileCLIP2-S0 is Apple's research-only licence (`apple-amlr`), so it can't go in a product as it is.

## The models we tried (no longer a slide)
- Tested on a Mac on 18 Dec 2026, on photos from our own recording: 11 with the keys, 7 with the ID card, and 12 with neither, picked because they fooled earlier models.
- **YOLO-World v2 small**, with our own word list: keys 0 of 11, card 0 of 7. Reported keys in 18 of 87 photos, mostly a watch.
- **Mirage:** 2 and 3. Called the keys a cable, a wrench and a screwdriver.
- **Qwen2.5-VL 3B, yes or no:** 11 and 2. Said keys for the keyboard in 2 of the 12 photos with neither.
- **Moondream 2 with a second look at each find:** 11 and 6. Keys in 1 of the 12, which may be real. Without the second look: 11 and 7, but false keys in 6 and false cards in 8 of the 12.

## The "What happens when I ask" slide
- Two real questions from the phone log, 19 Dec 2026. **Helmet**, 1:11 PM: search 128 ms, Moondream 95% on the first photo in 3.8 s. **Car**, 1:56 PM: search 149 ms, then 6, 15, 2, 20, 5 and 2%, 22.1 s in all. No car was ever filmed.
- Photos and match scores are the ones the app used. The bars are drawn, not real values. MobileCLIP makes 19 lists of 512 numbers for each photo: the middle, and 18 zoomed-in parts.

## The Black Mirror slide (the opening)

- “The Entire History of You”, Season 1, Episode 3, Channel 4, 18 December 2011, written by Jesse Armstrong. The stills belong to the makers of the show and are used here only to refer to it.

## The demo and the two walks (slides 3 and 4)

- `demo.mp4`: a narrated screen recording of the app on an iPhone, 20 December, 5:41 PM, in airplane mode, edited for length. Faces are hidden.
- `walk-1.mp4` and `walk-2.mp4`: the 1:44 PM and 2:19 PM walks, rebuilt from the photos the app kept. Faces are hidden.
- Answers, percentages and times come from the phone's log. Right or wrong was marked by us. Mic system: 2:29 PM, 99%, the speaker on a stand, confirmed by the person who asked. Christmas tree after walk 2: missed at 2:21 PM in a long sentence, found at 2:25 PM at 98%, with the 1:44 PM photo.
