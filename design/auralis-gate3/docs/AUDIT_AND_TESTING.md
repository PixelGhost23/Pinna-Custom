# Auralis Gate 3 — visual audit and testing

How the prototype was checked, what was found, what was fixed and what the SwiftUI build must still verify. Results come from the files in `docs/test-results/` (run date 2026-12-07). Re-run with `npm test`.

## Summary

| Check | Result |
|---|---|
| Render test, Gate 3 | **382 of 382 passed**: no page errors, no undefined template values, every Gate 3 board fits its canvas frame |
| Interaction test | **17 of 17 steps passed**, 0 page errors, 0 template warnings |
| Text contrast (WCAG 2.x AA, 4.5 : 1) | **24 of 24 token pairs pass** in Dark and Light |
| Standalone build | Opens from `file://` in Chromium with no errors; noise control and simulator verified live |
| Exported SVG assets | 12 illustrations and 4 glyphs parse as valid XML and render correctly on their own |

## Render test (`tools/test-render.js`)

Renders through `prototype/runtime/dc-lite.js` in headless Chromium and fails on any page error, console error or template value that resolves to undefined.

* All 23 screens × Dark and Light × 375, 393 and 440 pt (138 renders).
* All 23 screens under each of the 10 scenarios: disconnected, reconnecting, stale, nocase, low, btoff, denied, none, empty, dev (230 renders).
* The four sheets (save, import/export, add earbuds, share diagnostics) and the unverified-commands alert (5 renders).
* Every Gate 3 canvas board, checking that it fits the frame given in `canvas.json` (9 renders).

Gate 1 and Gate 2 boards are rendered too but only reported, because they are kept unchanged as history. Notes on them:

| Board | Note |
|---|---|
| Main.dc.html | renders 1440×3079 but its canvas frame is 1440×3000 |
| Identity.dc.html | renders 1440×3204 but its canvas frame is 1440×3200 |
| ConceptA.dc.html | undefined tabs |
| ConceptB.dc.html | undefined tabs |
| ConceptC.dc.html | undefined tabs |
| System.dc.html | renders 1440×3379 but its canvas frame is 1440×3200 |
| G2Hardware.dc.html | renders 1440×1938 but its canvas frame is 1440×1680 |
| Case.dc.html | renders 200×204 but its canvas frame is 200×200 |
| G2Home.dc.html | renders 1440×1403 but its canvas frame is 1440×1400 |

The size notes come from web fonts (Inter, Inter Tight) not loading in the offline test browser; the fallback font sets taller. On the design canvas, with fonts loaded, these boards fit. The `tabs` note is a Gate 1 concept board reading a value it never defines; it renders correctly. None of these boards is part of the Gate 3 deliverable.

## Interaction test (`tools/test-interaction.js`)

Drives the full prototype with its simulator and checks the live-state readout after each step, proving that one shared state sits behind every screen.

| Step | Result |
|---|---|
| Noise control → ANC marks the active profile as changed | pass |
| Apply profile “Run outside” sets ambient, level 4 and Bass boost | pass |
| Sound tab → Custom EQ | pass |
| Drag the 63 Hz point up | pass |
| Save the curve as a new preset “Bass test” | pass |
| Saved presets lists “Bass test” | pass |
| Import the sample presets file | pass |
| Close the sheet | pass |
| Developer → allow unverified commands needs confirmation | pass |
| Confirm the alert | pass |
| Simulator: out of range | pass |
| Home shows the Not connected banner and last-known battery | pass |
| Controls that need the earbuds are disabled while disconnected | pass |
| Reconnect | pass |
| Drain to low battery fires the banner | pass |
| Appearance → hide Profiles from Home | pass |
| Simulator: light appearance | pass |

Final state: `docs/test-results/interaction-final.png`.

## Contrast (`tools/extract-tokens.js`)

| Mode | Text | On | Ratio | AA |
|---|---|---|---|---|
| dark | label | background | 17.74 : 1 | pass |
| dark | label | cell | 15.93 : 1 | pass |
| dark | secondaryLabel | background | 8.31 : 1 | pass |
| dark | secondaryLabel | cell | 7.47 : 1 | pass |
| dark | secondaryLabel | cell2 | 6.6 : 1 | pass |
| dark | tertiaryLabel | background | 5.73 : 1 | pass |
| dark | tertiaryLabel | cell | 5.15 : 1 | pass |
| dark | accent | background | 11.06 : 1 | pass |
| dark | accent | cell | 9.94 : 1 | pass |
| dark | onAccent | accent | 8.6 : 1 | pass |
| dark | experimental | cell | 9.53 : 1 | pass |
| dark | destructive | cell | 6.29 : 1 | pass |
| light | label | background | 16.62 : 1 | pass |
| light | label | cell | 18.45 : 1 | pass |
| light | secondaryLabel | background | 5.26 : 1 | pass |
| light | secondaryLabel | cell | 5.84 : 1 | pass |
| light | secondaryLabel | cell2 | 5.11 : 1 | pass |
| light | tertiaryLabel | background | 4.53 : 1 | pass |
| light | tertiaryLabel | cell | 5.03 : 1 | pass |
| light | accent | background | 4.94 : 1 | pass |
| light | accent | cell | 5.48 : 1 | pass |
| light | onAccent | accent | 5.48 : 1 | pass |
| light | experimental | cell | 5.43 : 1 | pass |
| light | destructive | cell | 5.16 : 1 | pass |

## Visual audit

Run on the prototype in both appearances at 375, 393 and 440 pt. Full table: `docs/spec/VISUAL_AUDIT.md`.

**Fixed in Gate 3**

* Tertiary text was 4.1 : 1 (Dark, on cell) and 3.0 : 1 (Light). Raised to #848C93 / #687077 (5.2 and 4.8 : 1).
* Custom EQ had been locked behind Developer Mode, hiding a Phase 4 feature. It is available again with an Experimental label.
* Home layout (reorder and hide), a Phase 4 feature, was missing. Added to Settings › Appearance.
* Back labels truncated ("Cont…"): replaced by the iOS 26 circular back button.
* The toast overlapped the navigation title: moved above the tab bar.
* "Experimental" pills crowded rows: moved into the row subtitle as amber text.
* Earbud illustration: the ear tip read as a keyring loop; reshaped, and the graphite metal cap toned down.

**Passes**

* One accent; amber only for experimental and low battery; red only for destructive actions and errors.
* No text below 11 pt (11 pt only in the system tab bar); no monospace or command IDs outside Developer Mode.
* Selection never relies on colour alone; every list and connection state has copy and one clear action.
* "Sent", never "Applied"; stale battery is greyed with its age; a missing case reading shows "Not reported".

**Open: must be verified in the SwiftUI build**

* Round ± buttons and Home layout arrows are 36 pt visually: extend their hit areas to 44 pt.
* Dynamic Type up to AX5 (tiles stack to one column, keys become a list).
* Reduce Transparency and Increase Contrast fallbacks for the glass bars.
* Bold Text, Button Shapes, Smart Invert, and German and Russian string lengths.

## Screenshots

| Folder | Contents | Files |
|---|---|---|
| `screenshots/primary/` | Home, Sound, Controls, Battery, Settings in Light and Dark, 393 pt at 2× (834 × 1752 px) | 10 |
| `screenshots/all-screens/` | All 23 screens in Light and Dark at 1× | 46 |
| `screenshots/states/` | Connection, battery, empty, gating, sheet and alert states | 17 |
| `screenshots/boards/` | Every Gate 3 board at 1×; the prototype with its simulator in Dark and Light at 2× | 10 |

These are renders of the HTML prototype in Chromium, not iOS screenshots. Fonts fall back to Inter or the system sans-serif where SF Pro isn’t available.
