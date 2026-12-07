# Phase 4 roadmap – Galaxy Buds4 Pro feature expansion

Branch: `claude/phase4-buds4pro-features` (from the Phase 3 checkpoint `claude/phase3-checkpoint` @ `66bf8dd`).
Not merged into `main`. Evidence for every command: [PROTOCOL_EVIDENCE.md](PROTOCOL_EVIDENCE.md).
Per-feature status: [FEATURE_COMPATIBILITY_MATRIX.md](FEATURE_COMPATIBILITY_MATRIX.md).

> **Verification status.** The only hardware result so far is the developer-reported Phase 3
> one: build, install and the battery fix work on a Galaxy Buds4 Pro. Everything added in
> Phase 4 has **not** been tested on hardware. Code here has only been checked by the CI
> (`verify.yml`: swiftc test binary, translation check, unsigned Xcode build); the exact
> left/right battery mapping is still unverified.

## 1. What Phase 4 delivered

| Priority | Item | State | Notes |
| --- | --- | --- | --- |
| 1 | Siren detect (`0xDE`) | Implemented, **experimental** | Toggle in More features; marked "Experimental" |
| 2 | Voice detect timeout (`0x7B`) | Implemented, **experimental** | 5 / 10 / 15 s; shows "–" until set from the app |
| 3 | Buds4 Pro pinch / swipe | **Blocked** for production | The 12-byte `0x90` layout needs lighting and quick-launch bytes that can't be read over LE. Lab probe only (behind a confirmation). Production keeps the 7-byte layout that Phase 3 used |
| 4 | Customize ambient (`0x82`) | Implemented, **experimental** | Left / right / tone steppers |
| 5 | Listening profiles | Implemented (app-native) | Only sends allowlisted commands; shows what was sent |
| 6 | Named custom EQ presets | Implemented (app-native) | Unlimited, JSON import/export, A/B comparison |
| 7 | Battery freshness | Implemented | Values not confirmed for 120 s are dimmed and labelled "Last known" |
| – | Command allowlist | Implemented | `CommandSafety`: every send is checked; reset, FOTA and debug IDs can't be sent |
| – | Compatibility lab | Implemented | See §2 |
| – | Custom EQ after noise switch | Implemented (Buds4 Pro) | Resends the curve after the app's own noise switch |

Still blocked, with the lab test that would unblock it:

| Blocker | Lab test |
| --- | --- |
| Custom preset index 6 (Pinna) vs 7 (GalaxyBudsClient) | *Custom preset index* |
| Buds4 Pro ANC strength range | *Cancelling strength* (raw `0x83` 0 / 4) |
| 12-byte gestures | *Gestures (12-byte layout)*. Also needs a way to keep the user's lighting/quick-launch values, which LE can't read |
| Adaptive EQ / adaptive volume meaning on Buds4 Pro | *Adaptive EQ*, *Adaptive volume*. No production UI until confirmed |
| Fit test, in-ear state, setting read-back | Need RFCOMM status messages: **not possible** with public iOS APIs |

## 2. Compatibility lab (Stage 3)

Diagnostics → *Test earbuds*. Files: `Sources/Protocol/CompatibilityLab.swift` (model, tested),
`Sources/Protocol/FeatureTest.swift` (tests, probes, restore), `Sources/UI/FeatureTestView.swift`.

- **One command set per step.** Nothing is sent until the tester taps a step. Steps that send
  bytes the app can't restore (12-byte gestures) ask for confirmation first.
- **Exact bytes.** Each test has a *Commands* disclosure that lists every frame (`FD … DD`, with
  the CRC) for each step. The record keeps the frames of the last step that was run.
- **Write ≠ behaviour.** Outcomes are kept separate. *Write sent, not checked* and *Write
  failed* are recorded by the app. *Confirmed*, *Partly works*, *Doesn't work* and *Uncertain*
  are only ever set by the tester. Running a step again clears the earlier observation.
- **Restore.** After a result is marked, and when the screen closes, the app sends back what it
  shows (`FeatureTest.restoreCommands`). Siren detect falls back to Samsung's documented default
  (off). Where the earlier value is unknown (adaptive EQ/volume), nothing is sent and the row
  says *Not restored*.
- **Model and firmware.** Results persist per model ID, model number and firmware
  (`pinna.lab.<model>.<number>.<firmware>`). A firmware update starts a new result set.
  Results recorded before the firmware was known move to the full key.
- **Anonymized export.** *Copy anonymized results* produces Markdown, and *Export results
  (JSON)* produces the `pinna-lab-results/1` format. Both contain the model, model number,
  firmware, outcomes, frames and notes. Notes go through `DiagnosticsSanitizer`, which replaces
  the earbud name. Exports contain no identifiers. (*Send results to GitHub* still attaches the
  log, which contains the name, as its footer says.)
- **Never sent:** reset `0x50`, FOTA `0xB0–0xBE`, debug `0x15–0x17` / `0x20–0x2A`, `0x60`, `0x61`,
  `0xCF`. `CommandSafety.forbidden` and the controller enforce this. There is no fuzzing; every
  probe payload comes from GalaxyBudsClient.

### Suggested hardware session (Buds4 Pro)

1. Record the firmware (shown at the top of the lab).
2. Run the existing tests first (ANC, ambient, EQ, custom EQ, balance, gestures, find).
3. Run the experimental ones in this order: siren, voice detect timeout (time it with a
   stopwatch), customize ambient, custom preset index (6 vs 7), cancelling strength (finish on
   4), adaptive EQ / volume, and last of all the 12-byte gestures.
4. Before sharing, check the exported JSON for anything personal in the notes. Unredacted
   hardware captures must not be committed to this public repository.

## 3. App-native features (Stage 4): audit and design

The audit was done before adding anything:

| Feature | Already in Pinna | Phase 4 | Design / next step | Limits |
| --- | --- | --- | --- | --- |
| Custom listening profiles | – | **Done** | `ListeningProfile` (pure) + `ProfileStore` + `ProfilesView` | Writes only; state unverifiable |
| Unlimited named EQ presets, import/export, A/B | One custom curve | **Done** | `EQPresetLibrary`, `pinna-eq-presets/1` | — |
| Per-earbud battery analytics | 14-day history, chart, `BatteryStats.drainPerHour`/`estimate` per part | Reused | Add per-side drain on the history page | Samples only while iOS delivers BLE events |
| Discharge-rate estimation | `BatteryStats.estimate` ("≈ x left") | Reused | — | Needs ≥ 2 samples in one run |
| Uneven drain detection | – | Designed | Pure `BatteryStats.unevenDrain(samples)`: compare left/right `drainPerHour` over the same run; flag a difference > N %/h for ≥ 30 min | Depends on the left/right mapping, which is **unverified** → keep it off until the mapping is confirmed |
| Configurable alerts | Low battery at 15 % (re-armed at 20 %) | Designed | Store the threshold (10–50 %) per user; `LowBatteryWatch(threshold:)` already takes it; add an optional "case low" alert | Notifications permission; only while the app gets BLE events in the background |
| Fresh / stale indicator | Freshness was computed but not shown | **Done** | Home rings; widgets next (§3.1) | — |
| Improved reconnection | Alternates, state restoration (Phase 3) | Designed | Back-off schedule; reconnect on connection events (`registerForConnectionEvents`, iOS 13+) for known peripherals | iOS schedules background work; no guarantees |
| Last connected location | – | Designed, opt-in | Save one coarse location when the link drops (When-In-Use only; no background tracking); show on a map in Device | Location permission; privacy text; store on-device only |
| Siri / Shortcuts | Noise intents (`SetNoiseModeIntent`, toggle) | Designed | `ApplyProfileIntent(profile: ProfileEntity)`, `ApplyEQPresetIntent` with `AppEntity` queries over `ProfileStore` | Needs the BLE link; intent runs the app in the background |
| Focus automations | – | Designed | `SetFocusFilterIntent` with an optional profile; applied when the Focus turns on | Runs only when iOS calls the filter; the earbuds must be connected |
| Action Button | Through Shortcuts / Control | Documented | Same intents, exposed as a Control | iPhone 15 Pro and later |
| Home / Lock Screen widgets | Battery, noise, buds widgets | Designed | Add `fresh` to `SharedState` so widgets can show "last known" | WidgetKit refresh budget |
| Live Activities | Battery Live Activity | — | Add a last-known state | 8 h limit; started from the foreground |
| Control Center controls | ANC / Ambient / Off controls | Designed | A "profile" control (`ControlWidgetButton` + `ApplyProfileIntent`) | iOS 18 |

### 3.1 Next small, safe steps (no new protocol)

1. `SharedState` gains `fresh: [Int]` (it is optional, so older snapshots still decode). Widgets
   dim stale values like the app.
2. `ApplyProfileIntent` + `ProfileEntity` (App Intents) and a matching Control.
3. Configurable low-battery threshold (reuses `LowBatteryWatch`).
4. Uneven-drain detection. Keep it hidden behind the left/right mapping verification.

## 4. Architecture for the redesign (Stage 5)

No visual redesign has been done. This section describes the target structure and how to get
there without breaking the Phase 3 baseline.

### 4.1 Target layers

| Layer | Responsibility | Today | Target |
| --- | --- | --- | --- |
| Transport | CoreBluetooth central, discovery, connect, write, notifications, state restoration | `BudsController` (one class) | `BudsTransport` protocol + `CoreBluetoothTransport`; `MockTransport` for previews and tests |
| Protocol | Frames, CRC, message IDs, payload builders, allowlist | `Frame`, `BudsCommand`, `CommandSafety` | Unchanged (already pure) |
| Capabilities | What a model supports, which features are experimental | `BudsModel` | Unchanged; add `capabilities(firmware:)` once firmware differences are known |
| Device state | Connection, identity, model/firmware, battery merge | Inside `BudsController` | `DeviceState` value type, published by a thin `DeviceSession` |
| Requested settings | What the user asked for (last values sent) | `BudsSettings` + `SettingsStore` | Unchanged; documented as *requested*, not verified |
| Verified hardware state | What a tester confirmed | `LabSession` (per model/firmware) | Shown in the UI as "confirmed on firmware X" |
| Battery analytics | History, drain, estimates, freshness | `BatteryHistory*`, `BatteryMerge` | Unchanged + uneven drain |
| Profiles | Profiles, EQ presets | `ListeningProfiles`, `ProfileStore` | Unchanged |
| Diagnostics | Log, BLE diagnostics, sanitizer, lab | `BLEDiagnostics`, `DiagnosticsSanitizer`, `CompatibilityLab` | Unchanged |
| SwiftUI | Screens | `Sources/UI` | Home, Sound, Controls, Battery, Settings; views depend on protocols, not on `BudsController` |

Rules:

- Views never build frames. They call intent-level methods (`setSirenDetect`, `applyProfile`).
- Every send goes through one gate (`CommandSafety`), which is already the case.
- *Requested* and *verified* state stay separate types, so the UI can't present a write as
  confirmed.
- Pure layers (Protocol, Capabilities, analytics, profiles, lab) keep compiling into the swiftc
  test binary without UIKit or CoreBluetooth.

### 4.2 Migration steps (each one is a small, reversible commit)

1. Extract a `BudsControlling` protocol from what views use (`model`, `battery`, `state`,
   `canControl`, `send`, `firmware`, `modelNumber`, `deviceName`, `logText`). `BudsController`
   conforms to it, so there is no behaviour change.
2. Add `PreviewBuds: BudsControlling` with mock data (Buds4 Pro, 80/75/60 %, one value stale)
   and `#Preview`s for Home, Sound, Profiles and the lab. Previews can't work until step 1,
   because views take the concrete CoreBluetooth controller as an environment object.
3. Move connection/discovery code into `CoreBluetoothTransport`. `BudsController` becomes the
   session that combines transport, merge and settings.
4. Build the new screen structure on top (Home, Sound, Controls, Battery, Settings), one tab at a
   time, keeping the existing pages reachable until each replacement is tested on hardware.

## 5. Platform limits (background, privacy, battery, signing)

- **Transport.** Samsung's full protocol (status, fit test, setting read-back) uses Bluetooth
  Classic RFCOMM/SPP. iOS gives third-party apps no RFCOMM access without MFi (External
  Accessory, which Samsung earbuds don't declare). Pinna uses the BLE data channel only.
- **Background.** `bluetooth-central` lets iOS wake the app for BLE events of known peripherals.
  Scanning in the background is limited (service UUIDs only, slower). App Intents run without
  UI but still need the link. There is no guaranteed periodic background work.
- **Privacy.** The battery history, lab results, profiles and presets stay on the device. Any
  location feature must be opt-in, When-In-Use, store one coarse point and never upload it.
  Exports are anonymized; captures with real identifiers must not be committed.
- **Battery.** Avoid constant scanning. Reconnect on connection events. Throttle the battery
  history (already: 10-minute heartbeat) and widget reloads (already throttled in `WidgetSync`).
- **Signing and entitlements.** App Group (`Pinna.entitlements`) for widgets; `bluetooth-central`
  background mode; Live Activities (`NSSupportsLiveActivities`). A personal team works for
  device installs, but free-account installs expire after 7 days. Notifications need runtime
  permission only. Location (if added) needs `NSLocationWhenInUseUsageDescription`. **Not used,
  and not to be added:** private APIs, MFi/External Accessory, critical alerts.
