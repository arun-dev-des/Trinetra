# Find my things (iPhone app)

Remembers what the camera sees and answers "where are my keys?" out loud. Everything runs on the phone, offline.

The iPhone stands in for the B by Lenskart glasses: its camera, mic and speaker are the glasses' camera, mics and speakers, and the headset buttons are the temple taps. The screen is only a debug view.

## How it works

1. **Watch.** Once a second it keeps the sharpest frame. MobileCLIP2-S0 turns it into 19 vectors: the middle square plus 18 zoomed tiles, so small things are not lost.
2. **Remember.** Photos and vectors stay on the phone, for 7 days or 2,000 views. A view replaces an older one only if every part still looks the same.
3. **Ask.** MobileCLIP ranks every stored photo in milliseconds. Moondream 2 then looks at the best ones, about 4 seconds each, until it is at least 80% sure.
4. **Answer.** It says when it last saw the thing and shows the photo. If Moondream isn't sure about any photo, it says it doesn't think it has seen it.

## Say or tap

| Say | Does |
|---|---|
| "Where are my keys?" | Finds the thing. Say "where", "find", "seen" or "lost" with its name |
| "Pause memory" / "Resume memory" | Stops and starts watching |
| "Forget everything", then tap | Erases all stored photos |

Tap (headset play / pause): next match. Double tap: what is stored. Long press: how it works.

## Run it

Needs a Mac with Xcode 26, and a real iPhone on iOS 17 or later (tested on an iPhone 15). The Simulator has no camera.

1. Open `BSimulator.xcodeproj`, choose your own team under Signing, and run it on the phone.
2. Add the two Moondream files (1.8 GB, too big for this repository). They come from `ggml-org/moondream2-20250414-GGUF` on Hugging Face, with the text model reduced to Q4_K_M. Name them `moondream2-text-q4.gguf` and `moondream2-vision-f16.gguf`, put both in a folder called `models`, and copy it over:

```sh
xcrun devicectl device copy to --device <your iPhone> \
  --domain-type appDataContainer --domain-identifier com.arunkumar.bsimulator \
  --source models --destination Documents/models
```

Without them the app still answers, but unchecked. Deleting the app deletes the models and the memory.

## Measured

- **22 of 24 questions right** on a 69-second recording, worked out from Moondream's results on the phone. The 80% rule was chosen with the same questions, so expect a little less in real use.
- **By voice:** keys and tablet, both right. 11 seconds for the first question, 4 for the next.

## Known limits

- Keys can match a laptop keyboard. Water bottle and extension board were wrong in the test.
- Speech without "where", "find" or a similar word is ignored, with no reply.
- The phone gets warm. iOS pauses the camera when the app is in the background.

## Code

```
BSimulator/
  Glasses/   camera, speech in and out, taps, audio route, built-in commands
  Memory/    Clip (MobileCLIP), SightMemory (stored views and search), Moondream (checks a photo)
  Skills/    FindThingsSkill, and the Skill protocol it follows
  Models/    MobileCLIP2-S0 as Core ML, and its tokenizer table
  UI/        debug view and settings
Frameworks/  llama.cpp release b13489, iPhone part only
```

llama.cpp, MobileCLIP and Moondream belong to their authors and keep their own licences.
