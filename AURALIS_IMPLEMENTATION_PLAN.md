# Auralis — native implementation plan (Gate 4)

Auralis is the provisional name for an independent Galaxy Buds4 Pro companion built on Pinna
(MIT, © 2026 ZASAonSK). This plan maps the approved Gate 3 design (`design/auralis-gate3/`) onto
the working Phase 4 app with a native SwiftUI presentation layer. Bluetooth, protocol, storage and
identity stay as they are.

| | |
| --- | --- |
| Branch | `claude/auralis-native-implementation` |
| Started from | `design/auralis-gate3` @ `b7c1515` (Phase 4 app @ `89eb094` + the design package). Tag `auralis-impl-start` |
| Not modified | `main`, `claude/phase3-checkpoint`, `claude/phase4-buds4pro-features`, `claude/vibrant-galileo-6opsh5`, `design/auralis-gate3` |
| Status | [AURALIS_IMPLEMENTATION_STATUS.md](AURALIS_IMPLEMENTATION_STATUS.md) |
| Preservation | [AURALIS_FEATURE_PRESERVATION.md](AURALIS_FEATURE_PRESERVATION.md) |

## 1. Source mapping

| Gate 3 design | Native implementation |
| --- | --- |
| `tokens/tokens.json` colours (light, dark) | `Sources/Shared/AuralisTokens.swift` (exact hex), `AuralisColors.swift` (dynamic `UIColor`, Increase Contrast variants). Shared with the widget extension |
| Spacing, radii, 44 pt targets | `AuralisMetrics` in `Sources/UI/Auralis/Design/AuralisComponents.swift` |
| Hardware plate, Material Keys, level steps, tiles, chips, banner, toast | `AuralisComponents.swift` |
| Brand symbol, lockup, app icon (light/dark/tinted) | `Assets.xcassets/Brand`, `Assets.xcassets/AppIcon.appiconset` |
| Earbud and case illustrations (SVG with blur filters) | Rasterised to `@2x/@3x` PNG in `Assets.xcassets/Hardware` (the SVG filters don't render in asset catalogs) |
| Noise-mode glyphs | Vector SVG templates in `Assets.xcassets/Glyphs` |
| Five-tab prototype | `AuralisRouter.swift` (`AuralisTabView`, one `NavigationStack` per tab) |
| Home, Sound, Controls, Battery, Settings screens | `Sources/UI/Auralis/Screens/*.swift` |
| State wording (Sent, Set by Auralis, Last known, Not reported) | `Sources/UI/Auralis/Core/AuralisCore.swift` |

The presentation layer is thin: screens read `AuralisModel` (an `ObservableObject` that forwards
the existing `BudsController`, `SettingsStore`, `ProfileStore`, `BatteryHistoryStore` and
`HomeLayout`) and call the existing setters. Pure logic lives in `AuralisCore.swift`, which
needs only Foundation and the protocol layer, so it is unit-tested without a simulator.

## 2. Sequence (one commit each)

1. Branding and assets: icon, symbol, hardware art, display name, URL scheme, licences.
2. Design system and presentation core.
3. Screens and navigation (replaces the Pinna views; logic ported, not rewritten).
4. Widgets, Live Activity and Control Center restyle.
5. Tests and CI.
6. Documentation.

## 3. Preservation matrix

The full matrix is [AURALIS_FEATURE_PRESERVATION.md](AURALIS_FEATURE_PRESERVATION.md). In short:
no file in `Sources/Protocol`, `Sources/Bluetooth`, `Sources/Shared/SharedState.swift`,
`WidgetIntents.swift`, `NoiseIntents.swift`, `Config/` or the entitlements changed. The only
non-UI edits are presentation strings (Live Activity fallback name, Bluetooth usage text) and
the display name / URL scheme in `project.yml`.

## 4. Risks and how they are handled

| Risk | Handling |
| --- | --- |
| Showing a setting as applied when the earbuds never confirm it | The UI says "Sent" (iOS accepted the write) and "Set by Auralis". Detected from the controller's own log line for an issued write; no store change |
| Breaking saved data | No new formats. Existing keys reused (`pinna.home.cards`, `pinna.onboarded`, `pinna.liveActivity`, `pinna.lowBatteryAlert`). New keys are local preferences only (`auralis.*`) |
| Custom EQ slot index (6 vs 7) on Buds4 Pro | Not guessed: `BudsCommand.customPreset` (6) is unchanged, and the UI marks custom EQ *Experimental* on Buds4 Pro |
| 12-byte gesture layout | Lab only. Consumer Controls shows pinch-and-hold and noise cycling; swipe and head gestures are not offered as working |
| Too much BLE traffic from the EQ curve | Dragging changes the curve locally; one explicit "Send this curve" writes it, quantised by the existing builder |
| Liquid Glass APIs | Not used. iOS 16 deployment target; materials and solid token colours are the fallback everywhere |
| New strings in 12 languages | Tables must keep identical keys (CI check), so new Auralis strings show in English for now. Existing keys are reused where the wording fits |

## 5. Availability checks

- iOS 16.0 deployment target kept. `onValueChange` and `Motion.smooth` wrap iOS 17 APIs.
- Charts (iOS 16) for the battery history and EQ editor.
- Live Activity: iOS 16.2. Control Center controls: iOS 18. Unchanged gates.
- `LabeledContent`, `NavigationStack`, `ShareLink`, `Transferable`: iOS 16.

## 6. Testing strategy

1. The existing regression binary, unchanged: `Tests/main.swift`.
2. New presentation binary: `Tests/Auralis/main.swift` (tokens against `tokens.json`, deep links,
   connection phases, freshness, requested vs reported, EQ quantisation, gating, profile matching,
   Home layout migration, old settings decoding, brand assets, localisation tables).
3. CI `Verify` on macOS 26 / Xcode 26: both binaries, the translation check, `xcodegen generate`
   and an unsigned Debug build for the device SDK, with bundle ID, App Group and display-name
   assertions.
4. Physical iPhone checklist: see AURALIS_IMPLEMENTATION_STATUS.md.
