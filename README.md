# Trinetra

A third eye that remembers where you keep things.

- **The app:** [`ios/`](ios/README.md), an iPhone app that answers "where are my keys?" from what its camera has seen, offline.
- **The pitch:** the rest of this repository, one page where "Where’s my" stays and the object changes, followed by two slides on how common forgetting is, one that plays a demo of the app (Space plays, ↑ ↓ jump, M mutes), one with two real walks (↑ ↓ jump to each thing, Space plays), one on the models we tried, one that walks through a real question (→ for each step, C to switch question), one on how well the app does, and one on models and cost. On the results slide, press E, scroll down or use the button to open the evidence page (`/evidence`): everything we asked for at the venue, with the photos each version showed. Faces are hidden.

## Run the pitch

Needs Node 20.9 or newer, and a current Chrome or Safari (WebGL 2).

```sh
npm install
npm run dev
```

Open http://localhost:3211/present

## Share it

Every push to `main` puts the pitch online with GitLab Pages: https://trinetra-0e05d1.gitlab.io/present/. `npm run static` makes the same plain files in `out/`.

## Present it

| Key | Does |
|---|---|
| → ← (or a clicker) | Next and previous slide |
| ↑ ↓ or 1–6 | Change the object on the eye |
| A | Show the photo the prototype really took (band-aid, tablets, keys) |
| Space | Pause the loop |
| 0 | Back to the eye |
| F | Full screen |

## Change it

- Words, timing and answers: `content/present.json`
- Pictures: `public/present/<word>.jpg`, real photos in `public/present/real/`. Dropping a picture on the page also works.
- Data slides: `components/present/Data.tsx`. Sources and sums: `content/data-sources.md`
