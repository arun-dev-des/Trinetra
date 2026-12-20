# Find my things (iPhone app)

Remembers what the camera sees and answers "where are my keys?" out loud. It works fully offline. An optional online check, off by default, also says where the thing is.

The iPhone stands in for the B by Lenskart glasses: its camera, mic and speaker are the glasses' camera, mics and speakers, and the headset buttons are the temple taps.

## How it works

1. **Record.** Nothing is saved until you start a recording. Then, once a second, it keeps the sharpest frame. MobileCLIP2-S0 turns it into 19 vectors: the middle square plus 18 zoomed tiles, so small things are not lost.
2. **Remember.** Photos and vectors stay on the phone, for 7 days or 2,000 views. A view replaces an older one only if every part still looks the same.
3. **Ask.** MobileCLIP ranks every stored photo in milliseconds. Moondream 2 then looks at the best ones, about 4 seconds each, until it is at least 80% sure.
4. **Answer.** It says when it last saw the thing and shows the photo. If Moondream isn't sure about any photo, it says it doesn't think it has seen it.

## B Tags

A B Tag is a thing the glasses should look out for. In the B Tag tab, hold it in the box and say "Remember my keys". Turn it slowly while five photos are taken.

While recording, each frame's 19 vectors are compared with the tag photos. That adds less than a millisecond, because the vectors are needed anyway.

| Score | Means | What happens |
|---|---|---|
| 0.55 or more | Clearly the thing | Saved, and becomes the tag's "last seen" |
| 0.42 to 0.55 | Maybe | Saved. If the thing wasn't clearly seen in that recording, Moondream checks the best two photos afterwards |
| Below 0.42 | Not it | Dropped |

- **Only save my B Tags**, a switch in the Record tab, is on by default once there is a tag. Off saves a photo every second, as before, and tags are still noticed.
- **Hot phone.** Frames are still checked every second, and the last frame is checked before a recording ends.
- **Recording is quiet.** It doesn't announce what it sees. Stop, then ask.
- **Ask** answers from the newest clear sighting of a tag, without waiting for Moondream. If there are only possible sightings and Moondream isn't sure either, it shows the best one as "might be it".
- Tag photos stay on the phone, in `Documents/b-tags`.

## Online check (optional)

Turn it on in Settings. The best three photos for a question go to our own AWS service ([`cloud/`](../cloud/look.py)), where Claude Opus 5.5 says whether the thing is there and where: "On the wall, above the switchboard."

- **Guard first.** Before anything is sent, the phone holds back photos that look like an ID or bank card, or that contain such numbers. Questions about cards, IDs, passports and documents never go online.
- **Moondream is the backup.** No network, no answer in 8 seconds, or no photo allowed out: the phone checks by itself.
- **Trace.** The app's log shows what the guard held back, each verdict, the time and the estimated cost. The service logs the same per request, never the photos.

Set up: sign in to AWS as profile `trinetra`, run `cloud/deploy.sh`, then copy `cloud/online.json` to the phone's `Documents` folder. That file holds a secret, so it is never committed.

## Three tabs

- **Ask.** Say, type or tap a thing. It searches what you recorded; the camera is off here. The answer shows the photo with the spot outlined; "Not there" goes to the next match.
- **B Tag.** Show it a thing and name it. The list shows when each one was last seen.
- **Record.** Saves the sharpest photo of each second, or only those with a B Tag, for up to ten minutes. What you say becomes a timed note. Recordings can be played back and deleted in the app, and are kept in `Documents/test-frames` until then.

The camera is on in B Tag and Record, so you can aim, but nothing is saved before you name a thing or press record. A recording goes on if you switch tabs, and ends when the app leaves the screen.

## Say or tap

| Say | Does |
|---|---|
| "Where are my keys?" | Finds the thing. Say "where", "find", "seen" or "lost" with its name |
| "Remember my keys" | Makes a B Tag, or adds five photos to one with that name |
| "Start recording" / "Stop recording" | Works from any tab |
| "Forget everything", then tap | Erases all stored photos |

Tap (headset play / pause): next match. Double tap: what is stored. Long press: how it works.

## Run it

Needs a Mac with Xcode 26, an Apple ID, and a real iPhone on iOS 17 or later (tested on an iPhone 15). The Simulator has no camera.

### 1. Install the app

1. Get the code: `git clone https://gitlab.com/arun.dev.des/Trinetra.git`
2. Open `ios/BSimulator.xcodeproj` in Xcode.
3. Select the BSimulator target, then Signing & Capabilities. Choose your own team and change the bundle identifier to one of your own, such as `com.yourname.bsimulator`.
4. Connect the iPhone. If asked, turn on Developer Mode in Settings > Privacy & Security, and restart the phone.
5. Choose the iPhone in Xcode and press Run. If iOS blocks the app, trust your certificate in Settings > General > VPN & Device Management.
6. Allow the camera, microphone and speech recognition. The app is called **B Simulator** on the phone.

### 2. Add Moondream

Moondream checks each photo before the app answers. Without it the app still answers, but unchecked. Its two files (1.8 GB) are too big for this repository, so make them on the Mac. This needs [Homebrew](https://brew.sh) and downloads 3.7 GB:

```sh
brew install llama.cpp hf
hf download ggml-org/moondream2-20250414-GGUF --local-dir moondream
mkdir models
llama-quantize moondream/moondream2-text-model-f16_ct-vicuna.gguf models/moondream2-text-q4.gguf Q4_K_M
cp moondream/moondream2-mmproj-f16-20250414.gguf models/moondream2-vision-f16.gguf
```

Then copy them to the phone, with your iPhone's name and your bundle identifier:

```sh
xcrun devicectl device copy to --device "<your iPhone>" \
  --domain-type appDataContainer --domain-identifier com.yourname.bsimulator \
  --source models --destination Documents/models
```

Close and reopen the app. Settings (the gear in the Ask tab) should show Moondream 2 as "Checks the photo". Deleting the app deletes the models and the memory.

### 3. Test it

| Do | Expect |
|---|---|
| In **Record**, start recording. Slowly show a few things, such as keys and a bottle, then stop | The recording appears in the list |
| In **Ask**, say or type "Where are my keys?" | The photo with the keys outlined, and when it saw them |
| Ask for something you never showed | "I don't think I've seen" it. This can take up to 28 seconds |
| In **B Tag**, hold your keys in the box and say "Remember my keys". Record them again, then ask | A faster answer, from the newest clear sighting |
| Turn on airplane mode and ask again | It still answers. If your phone's language has no offline speech recognition, type instead |

If you have made a B Tag, recordings keep only tagged things. To record everything, turn off **Only save my B Tags** in the Record tab. The online check is optional and needs your own AWS setup (see above).

## Measured

- **22 of 24 questions right** on a 69-second recording, worked out from Moondream's results on the phone. The 80% rule was chosen with the same questions, so expect a little less in real use.
- **By voice:** keys and tablet, both right. 11 seconds for the first question, 4 for the next.

### B Tags

Tested on recorded frames, mostly with tag photos from one day and frames from another. The limits 0.42 and 0.55 were chosen on these same frames, so expect less in real use.

| Thing | Frames with it | Clearly seen | Clear or maybe |
|---|---|---|---|
| Keys | 13 | 12 | 13 |
| Tablet strip | 19 | 16 | 18 |
| Lotion bottle, tagged from the front only | 10 | 3 | 4 |

Of 580 checks on frames without the thing, 0 came out as clear and 26 as maybe.

## Known limits

- **B Tags can be missed.** The bottle was missed when it lay on its side or in a dim drawer. Tag a thing from several sides, and again in dim light.
- **Small things score low.** A sunscreen tube on a desk scored 0.47 and 0.59, and keys on a table 0.42. Zooming in further or cutting the background out of the tag photos hardly helped.
- **Look-alikes match.** Another bunch of keys with a padlock was taken for the tagged one.

- Keys can match a laptop keyboard. Water bottle and extension board were wrong in the test.
- The guard held back all 10 PAN card frames in a 69-frame recording, plus 18 harmless ones. Its limit was chosen on those same frames, so it can still miss a card.
- Longer speech without "where", "find" or a similar word is ignored.
- The phone gets warm. iOS pauses the camera when the app is in the background.

## Code

```
BSimulator/
  Glasses/   camera, speech in and out, taps, audio route, built-in commands
  Memory/    Clip (MobileCLIP), SightMemory (stored views and search), TagMatcher (compares a
             frame with B Tags), Moondream (checks a photo),
             PrivacyGuard (what may leave the phone), Online (the AWS check)
  Skills/    FindThingsSkill (Ask), TagSkill (B Tag), RecorderSkill (Record), and the Skill protocol they follow
  Models/    MobileCLIP2-S0 as Core ML, its tokenizer table, and the average photo vector for B Tags
  UI/        the three tabs, settings and a debug log
Frameworks/  llama.cpp release b13489, iPhone part only
```

llama.cpp, MobileCLIP and Moondream belong to their authors and keep their own licences.
