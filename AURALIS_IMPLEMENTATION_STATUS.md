# Auralis — implementation status

Branch `claude/auralis-native-implementation` · plan: [AURALIS_IMPLEMENTATION_PLAN.md](AURALIS_IMPLEMENTATION_PLAN.md)
· preservation: [AURALIS_FEATURE_PRESERVATION.md](AURALIS_FEATURE_PRESERVATION.md)

Statuses: **Not started** · **Implemented** (code written) · **Automated tests passed** ·
**Native build verified** (compiled by Xcode) · **Physical hardware verified** · **Blocked**.
A status is only raised with evidence; the evidence column says what that is.

## Verification summary

| Check | Result | Evidence |
| --- | --- | --- |
| Existing regression tests (`Tests/main.swift`) | **Not run** (CI had no runner) | Unchanged file; not runnable in the cloud container (no Swift toolchain) |
| Auralis presentation tests (`Tests/Auralis/main.swift`) | **Not run** (CI had no runner) | Not runnable locally for the same reason. Token values cross-checked against `tokens.json` with a script (16 solid colours, all equal) |
| Translation key check | Expected to pass | No `Localizable.strings` file changed |
| `xcodegen generate` + unsigned Debug build | **Not verified** | `Verify` run 47942272610 (commit `714b841`), attempts 1 and 2: *“The job was not acquired by Runner of type hosted even after multiple attempts”* (GitHub notice: macOS arm64 capacity constraints). No step ran. Infrastructure, not a code result; not retried further. Build on a Mac (MAC_SETUP.md) |
| Physical iPhone + Buds4 Pro | Not done | Checklist below |

## Stages

| Stage | Status | Notes |
| --- | --- | --- |
| A Plan | Implemented | AURALIS_IMPLEMENTATION_PLAN.md |
| B Branding | Implemented | Display name, icon light/dark/tinted, onboarding, about, licences, widget and Live Activity text. Identifiers unchanged |
| C Design system | Implemented | Exact token values, Increase Contrast variants, SF Pro with tabular numbers, components. No Liquid Glass API (iOS 16 target); solid and material fallbacks |
| D Presentation layer | Implemented | `AuralisModel`, `AuralisRouter`, core logic, DEBUG preview fixtures |
| E Navigation | Implemented | Five tabs, a NavigationStack per tab, reselect pops to root, sheets for Add earbuds and naming, deep links, saved tab |
| F Home | Implemented | Plate, banner, Material Keys and tray, profiles, tiles, layout preferences, first-run picker |
| G Sound | Implemented | Presets, 9-band editor with Charts curve, presets management, A/B, import/export, profiles, ambient, balance |
| H Controls | Implemented | Noise settings, gestures with pinch art, hold modes, calls, in-ear, find. 12-byte layout lab-only |
| I Battery | Implemented | Plate, estimates, 24 h / 7 d chart, alerts, Live Activity, empty states |
| J Settings | Implemented | Devices, Appearance, Home layout, Notifications, Widgets, Developer, Hardware lab, Diagnostics, About, Licences |
| K Widgets & system | Implemented | Restyled; same kinds, IDs, intents and App Group; widget deep links |
| L Accessibility | Implemented (deviations below) | Not checked with VoiceOver on a device |
| M Tests | Implemented | Not yet executed: CI got no macOS runner; run them on a Mac |

## Screens

| Screen | Status |
| --- | --- |
| Home | Implemented |
| Sound, EQ editor, Presets, Profiles, Profile editor, Ambient sound | Implemented |
| Controls, Noise control, Gestures, Find earbuds | Implemented |
| Battery, Battery history, Notifications | Implemented |
| Settings, Devices, Add earbuds, Appearance, Widgets & Shortcuts | Implemented |
| Developer, Hardware lab, Diagnostics, About, Licences | Implemented |
| Onboarding | Implemented |
| Widgets, Lock Screen, Live Activity, Control Center | Implemented (restyle) |

## Accessibility: what was done and known deviations

**Done:**
- 44 pt minimum for buttons, arrows and keys.
- Dynamic Type: Material Keys become a list, the plate stacks vertically, and tiles become one
  column at AX sizes.
- Every battery reading is a single accessibility element with a "last known" or "low" suffix.
- Selected states use the `isSelected` trait.
- Status changes are announced.
- Reduce Motion: the Find pulse becomes static and the key animations stop.
- Increase Contrast: stronger secondary text, separators, accent, amber and red.
- Low and experimental states always come with words, so colour is never the only signal.

**Deviations:**
1. New strings are English in all languages until translated.
2. Reduce Transparency changes nothing, because the design uses no blur materials apart from
   system bars.
3. Charts accessibility relies on Swift Charts' built-in audio graph plus per-point labels.
4. Not tested with VoiceOver, Voice Control or Switch Control on a device.

## Known limitations

- No local Swift compiler in the cloud session. Compilation depends on GitHub Actions `Verify`.
- The EQ preset curves for Normal…Treble boost are display approximations: Samsung doesn't
  publish them. Only the custom curve is the requested gain.
- The Custom EQ slot (index 6) is unverified on Buds4 Pro and labelled *Experimental*.
- The *Sent* status means iOS accepted the write. The earbuds never confirm settings over BLE.
- The GitHub issue links still open the upstream `ZASAonSK/Pinna` tracker (unchanged behaviour).
- Widgets and Control Center need an App Group, which a free Apple ID may not provide (see
  MAC_SETUP.md). A paid account is not required for the app itself.

## Physical iPhone checklist

Use iPhone + Galaxy Buds4 Pro (SM-R640). Mark each item with ✅ / ❌ and a note.

1. Install over an existing Pinna Custom build. Onboarding does **not** appear again, and the
   profiles, presets, Home order and battery history are still there.
2. Fresh install: onboarding shows three steps once. The Add earbuds sheet lists the Buds4 Pro;
   picking it connects.
3. Home: L/R/case battery matches Samsung's widget on another device or the case LED. After you
   close the case and wait 2 minutes, the case reads *Last known*. With no case it reads *Not
   reported*.
4. Noise keys: each mode switches audibly. The header shows *Sent*. Airplane mode or Bluetooth
   off gives *Not sent: earbuds aren't connected*.
5. Volume tile: the buttons step the volume, and the slider changes it once on release.
6. Sound: presets change the sound. Dragging the curve sends nothing until *Send this curve*. A/B
   switches between the curve and a preset.
7. Presets: export → import on the same phone round-trips. Rename and delete work.
8. Profiles: apply from Home; the chip becomes active. Change noise mode and the chip is no
   longer active.
9. Controls: touch lock, pinch-and-hold actions per side, and noise cycling are audible. Find
   rings and stops.
10. Battery: the chart fills after use, 24 h / 7 d switch, the low-battery alert fires at 15 %,
    and the Live Activity appears while connected.
11. Settings › Developer Mode: the lab appears. Experimental tests are locked until *Allow
    unverified commands* is on, and each asks before sending. Leaving the lab restores settings.
12. Diagnostics: *Share anonymized* contains no earbud name or identifiers.
13. Widgets: battery, noise and buds widgets show data. Tapping opens Home or Battery. Control
    Center ANC/Ambient/Adaptive/Off controls work without opening the app.
14. Appearance: Light/Dark/System, the finish switch, Home layout reorder and hide, and an AX5
    text size with no clipped controls.
15. VoiceOver walk-through of Home, Sound and Battery.
