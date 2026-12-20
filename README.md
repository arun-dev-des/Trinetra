# Trinetra

A third eye that remembers where you keep things.

**See it live: https://trinetra-jade.vercel.app** (a current Chrome or Safari). The evidence is at [/evidence](https://trinetra-jade.vercel.app/evidence/).

## Try the iPhone demo app

**[Read the iPhone app guide](ios/README.md)**, or go straight to:

- [Install it](ios/README.md#1-install-the-app) on your iPhone (needs a Mac with Xcode 26)
- [Add Moondream](ios/README.md#2-add-moondream), so it checks photos before answering
- [Test it](ios/README.md#3-test-it): what to do, and what should happen
- [What you can say or tap](ios/README.md#say-or-tap)

In short: press record, show it your things, stop, then ask "Where are my keys?"

## What is here

- **The app:** [`ios/`](ios/README.md), an iPhone app that answers "where are my keys?" from what its camera has seen, offline.
- **The pitch:** the rest of this repository, one page that opens on the Black Mirror episode with the same idea. Next comes the eye, where "Where’s my" stays and the object changes, followed by one slide on how common forgetting is, one that plays a demo of the app (Space plays, ↑ ↓ jump, M mutes), one with two real walks (↑ ↓ jump to each thing, Space plays), one that walks through a real question (→ for each step, C to switch question), one on how well the app does, one on models and cost, and one with the links. On the results slide, click a thing (or ↑ ↓) to see its photos. Press E, scroll down or use the button to open the evidence page (`/evidence`): everything we asked for at the venue, with the photos each version showed. Faces are hidden.

## Present it

| Key | Does |
|---|---|
| → ← (or a clicker) | Next and previous slide |
| ↑ ↓ or 1–6 | Change the object on the eye |
| A | Show the photo the prototype really took (band-aid, tablets, keys) |
| Space | Pause the loop |
| 0 | Back to the start |
| F | Full screen |

## Change it

- Words, timing and answers: `content/present.json`
- Pictures: `public/present/<word>.jpg`, real photos in `public/present/real/`. Dropping a picture on the page also works.
- Data slides: `components/present/Data.tsx`. Sources and sums: `content/data-sources.md`

## Run the pitch on your computer

Only needed to change it. Needs Node 20.9 or newer, and a current Chrome or Safari (WebGL 2).

```sh
npm install
npm run dev
```

Open http://localhost:3211/present

`npm run static` makes the same pitch as plain files in `out/`, ready for any web host.
