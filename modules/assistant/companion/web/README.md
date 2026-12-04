# Blue Line's on-screen character (from Roamies)

`desktop.html`, `roamies/*.js` and `onboarding/fonts/*` are the web front end of **Roamies** by Ken Kai
(https://github.com/KenKaiii/Roamies, commit 5974ebb3349e227c36e6559fd53f559e4a146e63), licensed under the
**GNU AGPL-3.0** (`LICENSE` here). The fonts are under the SIL Open Font License (`onboarding/fonts/OFL-*.txt`).

Sunbird runs this page as it is in a see-through layer over the screen (`scripts/blueline-overlay.py`) and drives it
with Blue Line's events (`modules/assistant/Companion.qml`). Changes made for Sunbird:
- `sunbird/shim.js` (new) stands in for the Tauri bridge; `desktop.html` loads it first.
- The globe look ("jarvis" in the code) is called **Blue Line** (`host.js` NAMES, `notch.js` label).
- `core.js` (`bootDesktop` place): the canvas only grows, in 256 px steps, and is hidden instead of shrunk, since
  WebKitGTK kept a graphics-card buffer for every size it had (hundreds of MB after some dragging).
- `sunbird/quiet.js` (new, loaded after `sfx.js`): the sounds of being called (wave, jump, land, wake, materialize, pop, listen, heard) are not played.
- `roamies/ink.js` (`card`): the pin, save-as-image and full-screen buttons are gone from card title bars (only ×).
- Removed from `people.js`: the looks that are tributes to characters from a film and a game, and the
  portrait of a real person (Ken Kai), which Sunbird does not ship.

`../brain/` holds Roamies' draw code from its sidecar (`draw.mjs`, `safety.mjs`, `countries.mjs`, AGPL-3.0), run with
Node by `../brain/blueline-draw.mjs` for Blue Line's draw tool (`scripts/assistant_tools/draw.py`). Sunbird's change:
`draw.mjs` imports `zod-stub.mjs` instead of the zod package (only its plain functions are used).
