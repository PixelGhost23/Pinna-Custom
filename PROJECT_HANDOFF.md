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
| Battery fix for both earbuds (Phase 3, part 2) | **Proposed, not implemented** — waits for a diagnostics capture from real Buds4 Pro |
| Compiled with Xcode | GitHub Actions `Verify` (macos-26, unsigned) **passed** on `850ffe4`. Not yet built/signed on the developer's Mac |
| Tested on iPhone + Buds4 Pro | **Not yet** with this branch |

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
               BatteryMerge          per-role merge of advertisement and GATT values
               BudsModel             per-model capabilities (Buds4 Pro = id buds4pro, SM-R640)
               Frame / BudsCommand   FD…DD message framing and settings payloads
  Shared/      App Group snapshot for widgets / Control Center
  UI/          SwiftUI screens (unchanged except the export source of Copy/Share)
Widgets/       WidgetKit extension (PinnaWidgets)
Tests/main.swift  precondition-based test executable, run by CI with swiftc
project.yml    XcodeGen spec  →  Pinna.xcodeproj (generated, git-ignored)
Config/        Pinna.xcconfig (identity) + optional Local.xcconfig (your team, git-ignored)
```

### Where battery values come from

```
                ┌─ Samsung advertisement (company 0x0075) ── AdvertisementGate ─┐
CoreBluetooth ──┤      header must be exactly 42 09 81 02 14 15 03 21 01        ├─ BatteryMerge ─ BatteryLevels ─ UI / widgets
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

## Phase 3 — proposed fixes (evidence-gated)

Nothing below is implemented. Each step names the capture that would justify it.

### P1 — Accept the Buds4 Pro header variant (preferred, smallest)

**Needs:** a diagnostics export from Buds4 Pro with at least one `variant 06` advertisement
whose `unverifiedPreview` matches reality. Real values come from GATT on the connected
earbud. In the same export, the `batteryValue` events give the authoritative level of the
connected earbud and of the case.

**Verification:** the preview's `caseLevel` must equal the GATT case value, and one of `a`/`b`
must equal the connected earbud. Repeat with the *other* earbud connected first: the
other of `a`/`b` must now match. That proves the layout and the left/right order without
guessing. Do it once with an earbud out of the case and the lid open, too (expect `FF`).

**Change:** add `06` to an explicit allowlist of verified header variants in
`AdvertisementDecoder`. Add the real captured frame(s) to `Tests/main.swift` with their
expected values. If the length or order differs (F4), extend the decoder's bootstrap rule
from that capture.

### P2 — Read the other earbud's Battery Service over a second, read-only link

**Use if:** P1 is not possible (no advertisement with battery, or one that cannot be decoded),
and diagnostics show each identity exposes only its own earbud (+ case).

**Change:** keep the winning control link as today. Hold a second connection to the other
known identity **only** for `180F` reads/notifications, never writing to it. Merge by `2904`
role. Needs careful testing: LE Audio stream stability, reconnect races and battery drain.

### P3 — Map additional `2904` descriptions

**Use if:** diagnostics show `unmapped 0x…` roles whose values match an earbud or the case.

## How to capture diagnostics (for P1–P3)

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
5. Commit the exports under `docs/captures/` (they contain the earbud name and iOS-local
   identifiers, nothing else). They are the test fixtures for P1.

Diagnostics are kept in memory since app launch only. Make an export before closing the app.

## Constraints kept

- Original interface unchanged. Only the text exported by *Copy*/*Share* grew.
- No private iOS APIs. CoreBluetooth only, as before.
- No battery value is shown that did not come from a verified path. The `06` preview is
  diagnostics-only and is never displayed.
- MIT license and upstream attribution preserved. Fork-derived ideas keep their credits in
  `CHANGELOG.md`.
