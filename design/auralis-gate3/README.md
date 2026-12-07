# Auralis — Gate 3 design package

**Auralis · Companion for Galaxy Buds4 Pro.** The complete Gate 3 design: an interactive prototype of
the whole app, its source, the original illustrations and brand assets, design tokens, and the
specification for building it in SwiftUI.

> **Status.** Preserved for review. This is *not* approval to implement. The iOS app on
> `claude/phase4-buds4pro-features` is unchanged: no Swift, Bluetooth, protocol, bundle-identifier,
> signing or saved-data change was made. Native SwiftUI work starts only after explicit approval.

## Open the prototype

**No install needed.** Open this file in any current browser (Safari, Chrome, Firefox, Edge), straight from disk:

```
design/auralis-gate3/prototype/standalone/auralis-prototype.html
```

It is one self-contained file (React, the renderer and every source inlined) and works offline.
The bar at the top switches between boards. Without network access the browser uses its system
font instead of Inter; on a Mac it uses SF Pro, as the app will.

To work on the **live sources** instead, serve the `prototype` folder (browsers block `file://` fetches) and reload after each edit:

```bash
python3 -m http.server 8000 --directory design/auralis-gate3/prototype
```

Then open http://localhost:8000/.

### What to review

| Board (menu at the top) | What it shows |
|---|---|
| **Auralis · Interactive prototype** (default) | The whole app on a 393 pt iPhone. Left: jump to any of the 23 screens. Right: the simulator (connection, battery age, case not reported, drain, charge, volume, Dark/Light, 375/393/440 pt, empty and sample data, reset) and the live state. |
| Every screen · Dark / Light | All 23 screens side by side; each phone works on its own. |
| States, gating and sheets | Connection problems, stale and missing battery, low battery, empty lists, capability gating, every sheet. |
| iPhone sizes | Home, Sound and Custom EQ at 375, 393 and 440 pt. |
| Widgets, Live Activity, Control Center, launch | Native integration designs and the platform limits table. |
| Specification | The same content as `docs/AURALIS_GATE3_SPEC.md`. |
| Gate 1 and Gate 2 pages | Earlier gates, kept unchanged as history. |

URL parameters open a board in a given state, for example
`auralis-prototype.html?board=App.dc.html&screen=eqEditor&theme=light&size=440`.
Parameters: `board`, `screen`, `theme` (dark, light), `size` (375, 393, 440), `scenario`
(normal, disconnected, reconnecting, stale, nocase, low, btoff, denied, none, empty, dev),
`sheet` (save, io, add, text), `alert` (unverified), `chrome` (false hides the side panels),
`still` (true stops timers), `bar` (0 hides the board menu).

### Simulated vs real

Nothing in the prototype uses Bluetooth. One local state object stands in for the earbuds; the
simulator panel plays the role of the hardware. In the app, only **battery** (left, right, case)
and **earbud volume** are reported by the earbuds; every other setting is a *requested* value that
is sent without acknowledgement, so the design says "Sent", never "Applied". Only battery is
verified on hardware (FEATURE_COMPATIBILITY_MATRIX.md). Features the matrix marks experimental are
labelled Experimental; lab-only commands stay behind Developer Mode and a confirmation.

## What is in this folder

```
design/auralis-gate3/
├── README.md                     this file
├── CLAUDE.md                     working rules for a Claude Code session in this folder
├── package.json                  scripts for build, tests, screenshots (dev only)
├── prototype/
│   ├── standalone/auralis-prototype.html   one-file build, opens from disk
│   ├── index.html                live-source viewer (needs a local HTTP server)
│   ├── src/                      SOURCE OF TRUTH: every .dc.html component, canvas.json, manifest.json
│   └── runtime/                  dc-lite.js (renderer), viewer.js (board menu), vendor/ React 18.3.1 (MIT)
├── assets/
│   ├── brand/                    final brand mark, app icon (Light, Dark, Tinted), lockups, xcassets, guidelines
│   ├── illustrations/            original earbud and case SVGs (graphite, silver; left, right; pinch zone; not reported)
│   └── glyphs/                   noise-mode glyphs (Off, Ambient, Adaptive, ANC)
├── tokens/                       tokens.json (colour, type, space, radius, motion) and tokens.css
├── docs/
│   ├── AURALIS_GATE3_SPEC.md     the full specification
│   ├── spec/                     the same, one file per topic (see below)
│   ├── AUDIT_AND_TESTING.md      visual and accessibility audit, test method and results
│   ├── DC_FORMAT.md              how to read and edit the .dc.html sources
│   ├── DECISIONS.md              approved direction and constraints from Gates 1–3
│   ├── source/                   gen_spec.py (single source for the spec docs and the spec board)
│   └── test-results/             render, interaction and contrast results (JSON), final interaction screenshot
├── screenshots/
│   ├── primary/                  the 5 tab roots, Light and Dark, 2× (834 × 1752 px, phone frame included)
│   ├── all-screens/              all 23 screens, Light and Dark, 1×
│   ├── states/                   connection, battery, empty, gating, sheet and alert states
│   └── boards/                   every Gate 3 board, plus the prototype with its simulator at 2×
└── tools/                        build-standalone, test-render, test-interaction, render-screenshots, export-assets, extract-tokens
```

Specification by topic, in `docs/spec/`: SCOPE, DESIGN_TOKENS, NAVIGATION, SCREEN_MAPPING (every
screen against the Phase 4 SwiftUI views), COMPONENTS, STATE_AND_MOCK_DATA, MOTION,
ASSET_INVENTORY, FEATURE_PRESERVATION, VISUAL_AUDIT, ACCESSIBILITY, NATIVE_INTEGRATIONS,
IMPLEMENTATION_ORDER.

## Rebuild, test and regenerate

Needs **Node 18+** and **Python 3.8+**. The tests and screenshots also need Playwright with Chromium:

```bash
cd design/auralis-gate3
```

```bash
npm install
```

```bash
npx playwright install chromium
```

| Command | Does |
|---|---|
| `npm run build` | Rebuilds `prototype/standalone/auralis-prototype.html` and `prototype/src/manifest.json` from `prototype/src`. No dependencies. |
| `npm run serve` | Serves the live-source viewer on port 8000. |
| `npm test` | Render test (every screen × both appearances × three widths, every scenario, sheet and board; fails on any error, undefined template value or board that outgrows its frame) and the interaction test (17 steps through the shared state). |
| `npm run screenshots` | Regenerates everything in `screenshots/`. |
| `npm run spec` | Regenerates `docs/AURALIS_GATE3_SPEC.md`, `docs/spec/*.md` and `prototype/src/G3Spec.dc.html` from `docs/source/gen_spec.py`. |
| `npm run tokens` | Re-extracts `tokens/` from the prototype and rewrites the contrast report. |
| `npm run assets` | Re-exports `assets/illustrations` and `assets/glyphs` from the source components. |

Typical edit loop: change a file in `prototype/src/` → `npm run build` → open the standalone file →
`npm test` → `npm run screenshots` if the visuals changed.

## Reproducing the design in a new session

Everything needed is in this folder; the original design canvas and the conversation are not
required. Start with `CLAUDE.md`, then `docs/DECISIONS.md` (what was approved), `docs/DC_FORMAT.md`
(how the sources work) and `docs/AURALIS_GATE3_SPEC.md` (how it maps to the app). The Phase 4 code
the spec refers to (`Sources/…`, `Widgets/…`) is in this same branch, unchanged.

The design was authored on a Claude design canvas (artifact
https://claude.ai/artifact/Nd2d1imR2E4kpWvxSsnpZx, private to its owner). `prototype/src` is a
complete copy of that canvas's project folder, including `canvas.json`, so it can be republished there.

## Licences and credits

* Auralis is built on **Pinna** by ZASAonSK, MIT License (see `LICENSE` at the repository root).
* React and React DOM 18.3.1, MIT License (`prototype/runtime/vendor/REACT-LICENSE.txt`).
* Inter Tight, SIL Open Font License (`assets/brand/source/fonts/InterTight-LICENSE-OFL.txt`); used in brand artwork only.
* Earbud and case illustrations, glyphs and brand assets are original work for this project. No Samsung imagery is used.
  Galaxy and Galaxy Buds are trademarks of Samsung Electronics; Auralis is independent and not affiliated.
