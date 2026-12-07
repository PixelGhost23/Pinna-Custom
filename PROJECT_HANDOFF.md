# Pinna-Custom — project handoff

Experimental fork of [ZASAonSK/Pinna](https://github.com/ZASAonSK/Pinna) (MIT, © 2026 ZASAonSK —
see `LICENSE`, kept unchanged) aimed at **Samsung Galaxy Buds4 Pro (SM-R640)** on iPhone.

| | |
| --- | --- |
| Repository | `PixelGhost23/Pinna-Custom` (GitHub fork of `ZASAonSK/Pinna`) |
| Baseline checkpoint | `main` @ `83fc1c8` (upstream 1.12.1 + firmware notes), untouched. Tag `baseline/upstream-1.12.1` — see [MAC_SETUP.md](MAC_SETUP.md#baseline-tag) |
| Development branch | `claude/busy-dijkstra-5pgz4p` (review before merging into `main`) |
| Bundle ID / App Group | `io.github.pixelghost23.pinnacustom` (+ `.widgets`) / `group.io.github.pixelghost23.pinnacustom` — `Config/Pinna.xcconfig` |
| Local setup | [MAC_SETUP.md](MAC_SETUP.md) |
| History of this work | [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md) |

## Status at a glance

| Item | State |
| --- | --- |
| Repository audit (Phase 1) | Done — findings below |
| Local build preparation (Phase 2) | Done — xcconfig identity, docs, verify CI |
| Diagnostics + regression tests (Phase 3, part 1) | Implemented on the branch |
| Battery fix for both earbuds (Phase 3, part 2) | **Implemented** on the branch from the developer's Buds4 Pro captures (experimental `06` decoder) — see [Phase 3 — implemented](#phase-3--implemented-session-2) |
| Display name | *Pinna Custom* up to Phase 4; *Auralis* on the Gate 4 branch (bundle ID unchanged) |
| Compiled with Xcode | **Developer-reported:** on the developer's Mac the Swift test binary passed, `xcodegen generate` succeeded and the app built and installed on the iPhone (Phase 3, `66bf8dd`). GitHub Actions `Verify` never got a runner for that commit |
| Tested on iPhone + Buds4 Pro | **Developer-reported:** the battery compatibility fix works on SM-R640 (Phase 3). Not independently verified: the exact left/right mapping (offset 34 = left), association timing, phone-connected adoption — see below |
| Recoverable checkpoint | Branch `claude/phase3-checkpoint` @ `66bf8dd` (pushed). Local tag `phase3/hardware-verified` (tag pushes are refused from the cloud session; push it from the Mac) |
| Phase 4 | **Implemented, not tested on hardware** on `claude/phase4-buds4pro-features` (from `66bf8dd`, not merged) — see [Phase 4](#phase-4--implemented-session-3) and [PHASE_4_ROADMAP.md](PHASE_4_ROADMAP.md) |
| Auralis (Gate 4) | **Native SwiftUI redesign on `claude/auralis-native-implementation`** (from `design/auralis-gate3` @ `b7c1515`, not merged). Display name *Auralis*, same bundle ID and data. See [AURALIS_IMPLEMENTATION_STATUS.md](AURALIS_IMPLEMENTATION_STATUS.md), [AURALIS_FEATURE_PRESERVATION.md](AURALIS_FEATURE_PRESERVATION.md) |

## Architecture

```
Sources/
  App/         PinnaApp (entry), App Intents, widget sync, Live Activity, battery history store, alerts
  Bluetooth/   BudsController  — CoreBluetooth central: scan, connect, GATT, battery merge, diagnostics
               SettingsStore   — last values sent (earbuds never report state over LE)
  Protocol/    Pure Foundation, compiled into the test binary:
               AdvertisementDecoder  Samsung 0x0075 "Easy Setup" advertisement → case / a / b
               AdvertisementGate     accept/reject decision + reason (new)
               BLEDiagnostics        raw capture + JSON export (new)
               BatteryMerge          per-role, per-source merge with fresh / last-known readings
               TokenAssociation      evidence-based learning of the broadcast token (new)
               EarbudIdentityPolicy  when a connectable device is the other earbud (new)
               DiagnosticsSanitizer  pseudonymised export for public sharing (new)
               BudsModel             per-model capabilities (Buds4 Pro = id buds4pro, SM-R640)
               Frame / BudsCommand   FD…DD message framing and settings payloads
  Shared/      App Group snapshot for widgets / Control Center
  UI/          SwiftUI screens (unchanged except Copy/Share export and the new *Share anonymized* row)
Widgets/       WidgetKit extension (PinnaWidgets)
Tests/main.swift  precondition-based test executable, run by CI with swiftc
project.yml    XcodeGen spec  →  Pinna.xcodeproj (generated, git-ignored)
Config/        Pinna.xcconfig (identity) + optional Local.xcconfig (your team, git-ignored)
```

### Where battery values come from

```
                ┌─ Samsung advertisement (company 0x0075) ── AdvertisementGate ─┐
CoreBluetooth ──┤      header 42 09 81 02 14 15 03 21 01 (verified), or the 06 ├─ BatteryMerge ─ BatteryLevels ─ UI / widgets
                │      variant + Buds4 Pro colour ID + 39-byte layout (exp.)    │
                └─ GATT 180F Battery Service on the ONE connected identity ─────┘   (newest change per role wins)
                       role from each instance's 2904 description:
                       0x010D left · 0x010E right · 0x0110 case
```

With LE Audio each earbud is its own LE peripheral (own iOS identifier, same name).
`BudsController` keeps **one** GATT link: it connects to the remembered identity and to every
other known identity in parallel, and the first to answer wins; the others are cancelled
(`didConnect` → `cancelAlternates()`).

## Phase 1 audit — findings

Evidence levels: **Code** = read in this repository; **Report** = your hardware observation;
**Hypothesis** = plausible, not yet confirmed.

### F1 — The advertisement path rejects the reported Buds4 Pro header (Code + Report)

`AdvertisementDecoder.isBudsFrame` compares all nine prefix bytes, and
`BudsController.didDiscover` returned before decoding when it failed (1.12.1, now
`AdvertisementGate` → `unverifiedHeaderVariant`). If Buds4 Pro send
`42 09 81 02 14 15 06 21 01`, **every** advertisement is dropped, so the left/right/case values
that the advertisement provides on Buds3 Pro never arrive. `modelColorID` is gated the same way,
so model detection by colour ID is skipped too (model number `SM-R640` and the name still work).

The header mismatch is still your report, not a capture. The new diagnostics show it directly:
`"header": "variant 06"`, `"verdict": "unverifiedHeaderVariant"`.

### F2 — Only one earbud's GATT battery can ever be read (Code + Report)

Without the advertisement, battery comes only from the Battery Service instances that the
**single connected identity** exposes. Your observations match this exactly:

- whichever earbud connects first shows its battery, never the other one;
- the case shows (that identity also exposes a case-labelled instance);
- reconnecting does not help, because the same race repeats.

On Buds3 Pro the advertisement carried both earbuds, so the single link never mattered.
Which 180F instances each Buds4 Pro identity exposes is **not yet known**. The diagnostics list
every instance (`180F#n`), its raw `2904` bytes and role.

### F3 — Values with other 2904 descriptions are never shown (Code; relevance is a Hypothesis)

`BatteryMerge` stores any role but `BudsController` displays only `0x010D/0x010E/0x0110`.
A value whose `2904` description is something else, or that has no `2904`, is silently unused.
Diagnostics now flag it as `unmapped 0x…` or `unlabelled`.

### F4 — Accepting the `06` header alone may not be enough (Code)

Without a learned token, the decoder only accepts a battery block at byte offset 26 in a
37–39-byte blob whose third-from-last byte is `00` (the Buds3 Pro layout). If the Buds4 Pro blob
has another length or order, simply allowing `06` would find nothing, or worse, could read
unrelated bytes as percentages. This is why the variant is **not** decoded for display yet.

### F5 — Buds4 Pro model entry vs GalaxyBudsClient (cross-reference)

[GalaxyBudsClient](https://github.com/timschneeb/GalaxyBudsClient) (`da9da27`, 2026-11-29),
`Buds4ProDeviceSpec.cs` and `Constants.cs`:

| | Pinna `buds4pro` | GalaxyBudsClient | |
| --- | --- | --- | --- |
| Model number | `SM-R640` | `SM-R640` / build prefix `R640` | match |
| Colour IDs | 359, 360, 361 | Black 359, White 360, Apricot 361 | match |
| Ambient levels | 5 | `MaximumAmbientVolume = 4` (0…4) | match |
| ANC levels | 0 | no `AncLevel` feature | match |
| Adaptive mode | yes | `NoiseControlAdaptive` | match |
| Touch layout | `.advanced` | `AdvancedTouchLockSwipe` present | possibly incomplete (swipe); out of scope now |
| Case battery | — | `CaseBattery`, `ChargingState` (RFCOMM status) | not reachable from iOS |

**GalaxyBudsClient does not parse BLE advertisements at all.** It reads battery from the
RFCOMM `EXTENDED_STATUS_UPDATED` message (its Buds4 Pro test decodes `BatteryL = 70`,
`BatteryR = 89`). `docs/PROTOCOL.md` explains why iOS cannot use that channel. So it **cannot
confirm or refute** any advertisement offset. Only captures from your earbuds can.

### F6 — Other observations (no change made)

- *Report on GitHub* (`Sources/UI/Theme.swift`) opens an issue on **upstream** `ZASAonSK/Pinna`.
  Decide whether experimental reports should go to this fork instead.
- `build.yml` runs on every push to `main` of this fork: it creates a GitHub Release here.
  Its AltStore step is skipped while the `ALTSTORE_REPO_KEY` secret is unset, and still names
  the upstream bundle ID. The new `verify.yml` covers branches and PRs and publishes nothing.
- Display name stays `Pinna`, so with upstream Pinna installed there are two icons named
  *Pinna*. Change `INFOPLIST_KEY_CFBundleDisplayName` if that is a problem (UI frozen for now).

## Phase 3 — implemented (session 2)

Input: the developer's captures on SM-R640, firmware R640XXU0AZD2, Pinna-Custom 1.12.1 with
diagnostics. The raw captures stay private; only one sanitized frame (synthetic token) is in
`Tests/main.swift`.

| Observation (from captures) | Status |
| --- | --- |
| 949 Easy Setup advertisements, all rejected as `unverifiedHeaderVariant`; header `42 09 81 02 14 15 06 21 01` | Fact |
| 941 complete 39-byte frames: 26 status, 27–32 token, 33 case, 34 left (?), 35 right, 36–38 suffix | Layout fact; **left = offset 34 is a strong hypothesis** |
| Case and right match GATT on the right earbud (`180F#0` `…01 0E 01` = right, `180F#1` `…01 10 01` = case) | Corroborated |
| `0x65` (101) in a slot = that part unavailable (`45 52 65` right out, `65 50 64` case out) | Observed |
| Broadcast comes from a separate **non-connectable** peripheral and keeps arriving without the control link (Test 3) | Fact |
| Only one connectable identity learned; the left earbud alone could not be reached | Fact |

### What changed (one commit each)

1. **`06` decoder** (`36bb527`) — `AdvertisementDecoder.HeaderMatch.buds4ProExperimental`: only
   variant byte `06` from an explicit allowlist, **and** the model/colour ID at offset 14 must map
   to Buds4 Pro, **and** the frame must be exactly 39 bytes with the block at 26 validated
   (status, 6-byte token, 3 levels, strict suffix). No token search for `06`. Other variants stay
   rejected. `03` path unchanged. Advertising-only (26-byte) `06` frames decode to nothing.
2. **Battery merge** (`87aab90`) — `BatteryMerge.setRaw`: 0–100 is a level; >100 (`0x65`, `0xFF`)
   marks **only that role and source** unavailable; never clamped, never copied to another role.
   Per role/source timestamps; `reading(role)` returns value, source and `isFresh` (observed
   within 120 s and not marked unavailable since). Newest change wins, so GATT and broadcast
   complement each other. The UI still shows last-known values like upstream; freshness is
   published as `BatteryLevels.fresh` but **not displayed yet**.
3. **Token association** (`52709dd`, controller `13bd5f2`) — the −75 dBm rule is kept for
   immediate learning. A weaker frame can teach the token only through `TokenAssociation`:
   (a) its case + one earbud equal the connected earbud's GATT values, or (b) ≥ 8 observations
   over ≥ 20 s with matching model and mean RSSI ≥ −90 dBm — and in both cases **only one**
   candidate token in the last 120 s. Two candidates → `ambiguous`, nothing learned. Before a
   token is learned, a frame of another model than the selected earbuds is rejected
   (`modelMismatchBeforeTokenLearned`). Decisions are logged as `association` events.
4. **Identity policy** (`981c301`, controller `32cde5d`) — `EarbudIdentityPolicy`: a same-named
   connectable device is adopted as the other earbud only with the Samsung data path in its
   service data (as before) or when iOS lists it as connected to this iPhone with the data path
   (`retrieveConnectedPeripherals`, checked while the remembered identity does not answer).
   Anything else is only recorded as `earbudCandidate` in diagnostics. Non-connectable
   broadcasters never become identities. **Still one GATT control link**; no simultaneous links
   (no evidence they are needed now that the broadcast carries all three values).
5. **Sanitized export** (`9fef03a`, UI `d72b8e8`) — *Device → Diagnostics → Log → Share anonymized*:
   identifiers → `D001…`, names → `Earbuds-N`, tokens → `F0 00 00 00 00 0N`, consistently.
6. **Display name** *Pinna Custom* (`dba75cc`); build/verify workflows assert it.

### Verified by automated tests (`Tests/main.swift`, run by `Verify` on macos-26)

- `03` frames decode and gate exactly as before (existing fixtures unchanged).
- Sanitized `06` fixture → case 69, left 80, right 100. `45 52 65` → right unavailable, case and
  left kept; `65 50 64` → case unavailable; `FF` → unavailable, not clamped; 0 and 100 valid.
- Rejected: variant bytes `00`/`04`/`05`/`07`/`FF`; `06` with the Buds3 Pro or Buds4 (non-Pro)
  colour ID; every length below 39 and 40; wrong suffix; a shifted block; 26-byte frames.
- Gate: other token rejected after learning; weak signal not learned directly; model mismatch
  before learning rejected (both directions); partial frames accepted for the valid roles.
- Merge: 101/255 never stored; one role unavailable leaves the others; fresh vs last-known at
  120 s; GATT/broadcast newest-wins; reconnection clears GATT values only; a new pair starts empty.
- Association: GATT-corroborated learning, consistent-observation learning, waiting below the
  thresholds or without model match, ambiguity with two tokens, pruning after 120 s.
- Identity policy decision matrix; sanitizer consistency (no real identifier, name or token left).
- Unsigned Xcode build of app and widget; bundle ID, App Group and display name in Info.plists.

### Needs physical hardware (not verified)

Developer report after Phase 3: tests passed on the Mac, the app installed, and *the battery
compatibility fix works*. That confirms the overall result (more than one earbud plus case
shown). It does not by itself confirm the items below, which stay open until checked one by one.

1. **Left = offset 34.** Use the **left** earbud as control link and compare its GATT `180F`
   (`…01 0D 01`) with broadcast offset 34. Until then the left value rests on the hypothesis.
2. All three values shown; they keep updating with the control link down.
3. Token association in practice: time to learn at the usual RSSI; no ambiguity at home;
   other people's buds nearby are not adopted.
4. Phone-connected adoption of the other earbud (Test 3 scenario).
5. Reconnection, Forget / choose another pair, widgets and Live Activity with the new values.
6. Existing settings (ANC, EQ, gestures …) unchanged on Buds4 Pro.

## Phase 4 — implemented (session 3)

Branch `claude/phase4-buds4pro-features`, started from the Phase 3 checkpoint `66bf8dd`. Phase 3
behaviour is unchanged: the battery decoder, the identity gate and the production Buds4 Pro
gesture layout (7 bytes) are untouched. Plan, architecture and limits:
[PHASE_4_ROADMAP.md](PHASE_4_ROADMAP.md). Evidence: [PROTOCOL_EVIDENCE.md](PROTOCOL_EVIDENCE.md).
Status per feature: [FEATURE_COMPATIBILITY_MATRIX.md](FEATURE_COMPATIBILITY_MATRIX.md).

### What changed (one commit each)

| Commit | Change |
| --- | --- |
| `57b81c9` | Records the developer-reported Phase 3 result and the checkpoint |
| `ab9201e` | PROTOCOL_EVIDENCE.md, FEATURE_COMPATIBILITY_MATRIX.md |
| `bd54180` | New IDs `0xDE` `0x7B` `0x82` `0xDA` `0xD9` (GalaxyBudsClient evidence); `CommandSafety` allowlist enforced in `BudsController.send` |
| `e806df4` | Settings UI for siren detect, voice detect timeout, customize ambient on Buds4 Pro, all marked *Experimental*; `BudsSettings` moved to Protocol with optional new fields (old settings still decode); custom EQ resent after the app's own noise switch on Buds4 Pro |
| `8327aff`, `b821a77` | Named EQ presets (import/export, A/B) and listening profiles: model, store, pages |
| `8738249` | "Last known" battery values on Home; a timer re-publishes so values age even when the earbuds go silent |
| `615771e`, `216f3a4` | Compatibility lab: outcomes, frames, notes, per model + firmware, anonymized export, confirmation for risky probes, restore |
| `077a6ec` | Test-binary fix (duplicate top-level names, found by CI) |

### Verified by automated tests only

Command payloads for every new builder, including the 12-byte layout that matches GalaxyBudsClient's
Buds4 Pro test. The allowlist refuses reset/FOTA/debug IDs and accepts every builder and lab
step. Also covered: legacy settings decoding, presets (validation, all-or-nothing import, name
clashes, A/B), profiles (step order, partial failures), freshness display, lab outcomes, export
anonymization and per-firmware persistence.

### Needs physical hardware (not verified)

Every Phase 4 protocol feature is experimental: siren detect, voice detect timeout, customize
ambient, adaptive EQ/volume, ANC strength range, custom preset index 6 vs 7, and the 12-byte
gestures. Run the lab session in PHASE_4_ROADMAP.md §2. The left/right battery mapping is still
unverified. Nothing in Phase 4 has been compiled in Xcode by Claude; only the GitHub `Verify`
workflow has built it.

## Auralis — Gate 4 (session 4)

The approved Gate 3 design implemented natively. Plan: [AURALIS_IMPLEMENTATION_PLAN.md](AURALIS_IMPLEMENTATION_PLAN.md).

- **Code.** Screens live in `Sources/UI/Auralis/Screens`, components in `Design/`, and pure
  display logic in `Core/AuralisCore.swift`, tested by `Tests/Auralis/main.swift`. Colour tokens
  are in `Sources/Shared/AuralisTokens.swift` and shared with the widget.
- **Entry points.** `PinnaApp` → `RootView`, which shows `OnboardingScreen` once (`pinna.onboarded`)
  and then `AuralisTabView`. Deep links use `auralis://<tab>/<screen>`.
- **Unchanged.** BLE, protocol, stores and identity: see
  [AURALIS_FEATURE_PRESERVATION.md](AURALIS_FEATURE_PRESERVATION.md).
- **Diagnostics** are now under **Settings → Diagnostics**. The hardware lab is under
  **Settings → Developer Mode → Hardware lab**.

## How to capture diagnostics

1. Build and run this branch on the iPhone ([MAC_SETUP.md](MAC_SETUP.md)).
2. In iOS Settings → Bluetooth, make sure the Buds4 Pro are connected.
3. In Pinna: **Device → Diagnostics → Log → Copy** (or **Share**). The export is the usual
   log, then `--- Bluetooth LE diagnostics (JSON) ---`.
4. Record these scenarios in separate exports. For each, write down the real levels if you know
   them, e.g. from a Galaxy phone or the Wear app:
   - A: both earbuds in the open case, left connected first;
   - B: same, right connected first (*Reconnect* or close/open the case);
   - C: both in ears, playing audio;
   - D: one earbud in the case, one in the ear.
5. Use **Share anonymized** for anything that goes into the repository or an issue. **Never
   commit unredacted exports**; only reduced, sanitized frames belong in `Tests/main.swift`.

Diagnostics are kept in memory since app launch only. Make an export before closing the app.

## Constraints kept

- Original interface unchanged apart from one *Share anonymized* row in the Log section.
- No private iOS APIs. CoreBluetooth only, as before.
- No invented values: a broadcast value is shown only from a frame that passes the `06`
  structure, model, token and range checks; values >100 are unavailable, never clamped.
  The `06` path is marked experimental until the left offset is confirmed on hardware.
- MIT license and upstream attribution preserved. Fork-derived ideas keep their credits in
  `CHANGELOG.md`.
