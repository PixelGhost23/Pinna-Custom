# Development log — Pinna-Custom (Galaxy Buds4 Pro)

Newest entry first. Every entry says what was **verified** and how, and what was not.

## 2026-12-07 — Session 1: audit, build preparation, diagnostics

Branch `claude/busy-dijkstra-5pgz4p`, based on `main` @ `83fc1c8` (upstream Pinna 1.12.1).
Work done in a Claude Code cloud session (Linux, no Xcode, no iPhone, no earbuds).

### Hardware report received (from the developer, before this session)

- Pinna connects to Galaxy Buds4 Pro; earbud volume and case battery are available.
- Only one earbud battery appears — the earbud that connected first (left or right).
- Each earbud works on its own; reconnecting does not change it.
- Preliminary finding: advertisement header `42 09 81 02 14 15 06 21 01`, expected
  `… 15 03 21 01`. Treated as an unverified hypothesis.

### Done

1. **Audit** of the whole repository and of GalaxyBudsClient `da9da27`. Findings F1–F6 are in
   [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md#phase-1-audit--findings). Short version: the exact
   header check drops every Buds4 Pro advertisement if the `06` report is right, leaving only
   the GATT Battery Service of the one connected earbud, which matches every reported symptom.
   GalaxyBudsClient uses RFCOMM only and cannot confirm advertisement offsets.
2. **Checkpoint:** annotated tag `baseline/upstream-1.12.1` → `83fc1c8` created locally. The
   cloud session could not push tags (remote hung up), so recreate it from the Mac
   (MAC_SETUP.md). `main` on GitHub is untouched at `83fc1c8`, so the checkpoint holds.
3. **Build identity** (`e8bc610`): `Config/Pinna.xcconfig` sets bundle ID
   `io.github.pixelghost23.pinnacustom` and App Group `group.io.github.pixelghost23.pinnacustom`.
   `Config/Local.xcconfig` (git-ignored) holds `DEVELOPMENT_TEAM`. The entitlements file keeps
   its one App Group key; only the value became `$(PINNA_APP_GROUP)`. This was needed because
   upstream's group ID is registered to another team. `SharedState` reads the new
   `PinnaAppGroup` Info.plist key.
4. **Verify CI** (`6f880fd`): `.github/workflows/verify.yml` runs tests, the translation check and
   an unsigned Debug build on `macos-26` for non-main branches and PRs, publishing nothing.
5. **Protocol** (`ec1dfb6`): `AdvertisementDecoder.headerMatch`,
   `unverifiedVariantPreview` (diagnostics only), `AdvertisementGate` (same decision as 1.12.1,
   with a named reason) and `BLEDiagnostics` (bounded capture + JSON export). Regression tests
   cover the variant never being displayed, every rejection reason, gate/1.12.1 parity over every
   single-byte mutation of the reference frame, JSON format and bounded memory.
6. **Controller** (`850ffe4`): diagnostics recorded from the CoreBluetooth callbacks.
   *Copy*/*Share* in Device → Diagnostics export log + JSON. *Share* builds lazily.
   *Report on GitHub* unchanged. No visible UI change.

### Verification status

| Check | Result |
| --- | --- |
| Swift tests on Linux in the session | **Not run** — `download.swift.org` and Debian mirrors are blocked by the session's network policy |
| GitHub Actions `Verify` (tests + unsigned Xcode build, macos-26) on `850ffe4` | **Passed** — run [47752316001](https://github.com/PixelGhost23/Pinna-Custom/actions/runs/47752316001): test binary, translations, `xcodegen generate`, unsigned `xcodebuild` (Debug, iOS device SDK), bundle ID / App Group expanded in app and widget Info.plists. Compiles; not signed, not run |
| Xcode build on the developer's Mac | Not yet |
| iPhone + Buds4 Pro test | Not yet |

### Decisions

- The `06` header is **not** decoded for display. Its layout behind the header is unknown
  (finding F4), and the brief forbids invented values. The preview exists only in the export.
- The diagnostics are in memory only (start at launch, capped at 300 distinct advertisements
  and 1000 events), and record nothing while no earbuds are chosen.
- Display name kept as *Pinna*; upstream issue link kept. Both are listed in F6 for a decision.

### Next

1. Developer: build per MAC_SETUP.md, then capture scenarios A–D (PROJECT_HANDOFF.md).
2. From the captures, decide P1 (accept the header variant with real-frame tests), P2 (second,
   battery-only GATT link) or P3 (map more `2904` roles).

## 2026-12-07 — Session 2: Buds4 Pro `06` support (Phase 3)

### Input

Developer's hardware captures with 1.12.1 + diagnostics on SM-R640 (fw R640XXU0AZD2): 949
Easy Setup advertisements, all rejected as `unverifiedHeaderVariant`, 941 complete 39-byte
frames; GATT on the right earbud only (`180F#0` right = `64`, `180F#1` case = `45`); the
broadcaster is a separate non-connectable peripheral and keeps sending without the control
link. Full findings in [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md#phase-3--implemented-session-2).
Raw captures were **not** committed; the test fixture is sanitized (synthetic token).

### Done (commits on `claude/busy-dijkstra-5pgz4p`)

| Commit | Change |
| --- | --- |
| `36bb527` | Experimental `06` decoder: allowlisted variant + Buds4 Pro colour ID + exact 39-byte layout |
| `87aab90` | `BatteryMerge`: raw bytes per role/source, >100 = unavailable, fresh vs last-known (120 s) |
| `52709dd` | `TokenAssociation`: learn a weak-signal token only with GATT corroboration or consistent evidence; ambiguous → nothing |
| `981c301` | `EarbudIdentityPolicy`: adopt / candidate / ignore for the other earbud |
| `9fef03a` | `DiagnosticsSanitizer` + full test sections |
| `13bd5f2` | Controller: model-aware gate, association, per-role `setRaw`, `BatteryLevels.fresh` |
| `32cde5d` | Controller: identity policy, phone-connected earbud as alternate (still one link) — separate from the battery fix |
| `d72b8e8` | UI: *Share anonymized* (12 languages) |
| `dba75cc` | Display name *Pinna Custom*, CI assertions |

### Verification status

| Check | Result |
| --- | --- |
| Swift tests in the session | **Not run** locally (no Swift toolchain; downloads blocked) |
| GitHub Actions `Verify` on `dba75cc` | **Not run** — run [47860517469](https://github.com/PixelGhost23/Pinna-Custom/actions/runs/47860517469) was cancelled twice by GitHub before starting (*job was not acquired by Runner … capacity constraints* on macos-26). No test or build step executed; re-run it from the Actions page |
| Xcode build on the developer's Mac | Not yet |
| iPhone + Buds4 Pro with this code | **Not yet** — checklist in PROJECT_HANDOFF.md, *Needs physical hardware* |

### Decisions

- `06` stays **experimental**: left = offset 34 is not yet confirmed by the left earbud's GATT.
- Freshness is computed but not displayed, to keep the interface unchanged; the display keeps
  last-known values as upstream does.
- −75 dBm learning rule kept; weaker signals go through `TokenAssociation` instead.
- No second simultaneous GATT link: the broadcast carries all three values, so there is no
  evidence it is needed.
- Display name changed to *Pinna Custom* as requested; bundle ID unchanged. Not merged to `main`.

### Next

1. Developer: build this branch, run the hardware checklist, capture with *Share anonymized*.
2. If the left earbud's GATT matches offset 34 → drop the experimental label (decoder flag only).
3. Decide whether to show freshness (e.g. dim stale values) — a UI change, needs approval.

## Phase 3 hardware result (developer-reported)

Reported by the developer after pulling `claude/busy-dijkstra-5pgz4p` (`66bf8dd`) to the Mac:

- All Swift protocol, model and advertisement regression tests passed (local `swiftc` run).
- `xcodegen generate` succeeded; the app compiled and installed on the physical iPhone.
- **The battery compatibility fix works** on Galaxy Buds4 Pro (SM-R640).

Not covered by this report, still open: the precise left/right mapping (offset 34 = left is a
hypothesis until the left earbud's GATT is compared), association timing, phone-connected
adoption, reconnection and widgets. The GitHub Actions `Verify` run for this commit never got a
macOS runner, so the developer's local run is the only test execution.

Checkpoint: branch `claude/phase3-checkpoint` @ `66bf8dd` (pushed); tag `phase3/hardware-verified`
created locally (the cloud session cannot push tags). Phase 4 continues on
`claude/phase4-buds4pro-features`.

## 2026-12-07 — Session 3: Phase 4 (Buds4 Pro feature expansion)

Branch `claude/phase4-buds4pro-features` from the checkpoint `66bf8dd`. Not merged.

- **Research.** Sources: the Samsung Buds4 Pro page, GalaxyBudsClient @ `591e724` (Buds4 Pro spec,
  encoders, tests) and Pinna 1.12.1. Recorded in PROTOCOL_EVIDENCE.md with every ID's source; the
  conflicts (custom EQ index 6 vs 7, 7- vs 12-byte `0x90`) are left open for the lab.
  Samsung lists Gaming Mode, head gestures, 360 Audio and voice wake-up as Galaxy-only on iOS.
- **Safety first.** Every send now goes through `CommandSafety`. Reset, FOTA and debug IDs can't be
  sent even by the lab.
- **Implemented as experimental (priorities 1, 2, 4):** siren detect, voice detect timeout,
  customize ambient. **Blocked (3):** Buds4 Pro pinch/swipe in production, because the 12-byte
  layout echoes bytes that LE can't read; it's a lab probe instead.
- **App-native (5–7):** listening profiles, named EQ presets with import/export and A/B, and
  battery freshness on Home.
- **Lab.** Results are persisted per model/firmware; writes are kept apart from observations;
  frames are shown; the export is anonymized.
- **CI.** No Swift toolchain in the cloud container. The first `Verify` run on this branch found
  two duplicate top-level names in `Tests/main.swift` (fixed in `077a6ec`); the Protocol
  sources compiled.
- **Not done:** any hardware test, any Xcode build by Claude, a visual redesign (only the plan
  in PHASE_4_ROADMAP.md §4), widget freshness, App Intents for profiles.

## 2026-12-07 — Session 4: Gate 4, Auralis native implementation

Branch `claude/auralis-native-implementation` from `design/auralis-gate3` @ `b7c1515`, which is
the Phase 4 app @ `89eb094` plus the Gate 3 design package. A local tag `auralis-impl-start`
marks the start. Nothing was merged, and no protected branch was touched.

- **Approach.** A thin SwiftUI presentation layer in `Sources/UI/Auralis/` over the existing
  controller and stores. `AuralisModel` forwards them. `AuralisCore.swift` holds the pure
  display logic, which is unit-tested.
- **Replaced views.** The Pinna views were deleted and their logic was ported unchanged to the new
  screens: device picker, lab, diagnostics, history, profiles and presets.
- **Untouched.** No file in `Sources/Protocol`, `Sources/Bluetooth`, the shared widget state,
  intents or `Config/` changed (see AURALIS_FEATURE_PRESERVATION.md).
- **Assets.** The SVG hardware art uses blur filters that asset catalogs can't render, so it was
  rasterised to @2x/@3x PNG with headless Chromium. The noise glyphs stay as vector templates.
- **Developer gating.** The hardware lab sits behind Developer Mode. Experimental and lab-only
  tests also need *Allow unverified commands*, and each still asks before sending.
- **Localisation.** New strings are not added to the 12 tables, because CI requires identical key
  sets and there are no translations yet. They show in English.
- **Verification.** No Swift toolchain in the cloud container: swift.org downloads and container
  registries were blocked. Neither test binary was run locally; CI `Verify` on macOS 26 is the
  only compiler. See AURALIS_IMPLEMENTATION_STATUS.md for its result.
- **Not done.** Any hardware test, translations of the new strings, Liquid Glass (iOS 26)
  styling and App Intents for profiles.

