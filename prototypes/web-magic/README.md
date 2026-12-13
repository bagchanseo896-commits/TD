# web-magic — PROTOTYPE - NOT FOR PRODUCTION

**Hypothesis:** building the hand-cast Cleave on Small Magic v2.2.1 (MIT, three.js) gets the look of patch.gg's
Small Magic, which our Godot prototype (`../gdmp-demo/cleave`) could not reach by effects alone.

**Base:** Small Magic v2.2.1 by its authors, MIT (see `LICENSE`, `LICENCE-NOTES.md`), copied unchanged except:
- `src/spells.js`: the Cleave is the only spell (`ONLY`).
- `src/main.js`: hands (`src/hands.js`) write the input each frame; the book HUD (`src/book.js`).
- New: `src/hands.js` (gestures, a scripted demo pair), `src/camera.js` (webcam via MediaPipe, files not yet here),
  `src/book.js` (quiet HUD), `tools/demo-look.mjs` (stills + fps, no webcam).

**Run:** `node build.mjs`, then `node tools/serve.mjs dist 5561` and open
`http://127.0.0.1:5561/?sandbox&demo` (scripted hands). Keys and mouse still work (Small Magic's own controls).
`?cam` needs `public/mediapipe/` (see `src/camera.js`).

**Controls (webcam, ?cam):** head turns the view (K learns its rest again); left index points at the ground and a thumb-index pinch walks there, a fist stops; left palm swept turns the book's page; right hand casts (Cleave: index up = ready, thumb-index pinch = draw, let go = cut, fist before the pinch = put away; others: point, open). L hides the drawn hands, C the webcam picture. Tests: `node --test tests/unit`.

**Discovery (default):** Cleave is known from the start; Water is realised by playing at the pond (play.js); Fire by fanning a campfire's embers, Wind by sweeping through dandelions, Growth by holding a hand still over a wilted sprout (nature.js). Each place glints when near, answers more as it is played with, and ends in a light gathered before the eyes. `?pages` brings back the old loose pages.

**Status:** in progress. The wizard model is missing (see `MISSING_ASSETS.md`): the sandbox runs without it.
