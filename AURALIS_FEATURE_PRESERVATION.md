# Auralis — feature preservation

What the Auralis redesign keeps from the working Phase 4 app (`claude/phase4-buds4pro-features`
@ `89eb094`) and where each feature now lives. "Unchanged" means the file is byte-identical to the
starting commit (`b7c1515`); check with:

```bash
git diff --stat b7c1515 -- Sources/Protocol Sources/Bluetooth Sources/Shared/SharedState.swift Sources/Shared/WidgetIntents.swift Sources/Shared/BatteryActivity.swift Sources/Shared/NoiseModeOption.swift Sources/App/NoiseIntents.swift Sources/App/BatteryAlerts.swift Sources/App/BatteryHistoryStore.swift Sources/App/ProfileStore.swift Sources/App/WidgetSync.swift Config Tests/main.swift
```

Expected output: nothing (checked when this file was written).

## Types (unchanged)

| Type | File | State |
| --- | --- | --- |
| BudsController | Sources/Bluetooth/BudsController.swift | Unchanged |
| SettingsStore | Sources/Bluetooth/SettingsStore.swift | Unchanged |
| BudsCommand, FrameCodec | Sources/Protocol/BudsCommand.swift, Frame.swift | Unchanged (IDs and payloads) |
| CommandSafety | Sources/Protocol/CommandSafety.swift | Unchanged |
| AdvertisementDecoder, AdvertisementGate | Sources/Protocol | Unchanged (Buds4 Pro `06` header) |
| BatteryMerge (120 s freshness) | Sources/Protocol/BatteryMerge.swift | Unchanged |
| EarbudIdentityPolicy, TokenAssociation | Sources/Protocol | Unchanged |
| LowBatteryWatch, BatteryHistoryStore | Sources/Protocol, Sources/App | Unchanged |
| BudsModel | Sources/Protocol/BudsModel.swift | Unchanged |
| ProfileStore, EQPresetLibrary, ListeningProfile | Sources/App, Sources/Protocol | Unchanged |
| CompatibilityLab (LabSession), FeatureTest | Sources/Protocol | Unchanged |
| BLEDiagnostics, DiagnosticsSanitizer | Sources/Protocol | Unchanged |

## Behaviour

| Feature | Before (Pinna view) | Auralis | Notes |
| --- | --- | --- | --- |
| Discovery, auto-connect, reconnection | BudsController | Same | Banner offers Retry → `reconnect()` |
| Device picker (nearby list, likely earbuds, Show all, 3 s refresh) | DevicePickerView | `AddEarbudsSheet` | Same filter and timings; opened from Home, Devices and first run |
| Forget / reconnect | DeviceView | `DevicesScreen` | Same calls |
| L / R / case battery, Last known after 120 s, Not reported | HomeView | `HardwarePlate` (Home, Battery) | `BatteryCellState` uses `BatteryMerge.isLastKnown` |
| Earbud volume (LE Audio) | HomeView | Home Volume tile | Buttons step; slider sends once on release |
| Noise control (Off, Ambient, Adaptive, ANC) | HomeView | Material Keys on Home and Controls | Shows the mode Auralis last sent; "Sent" status |
| ANC strength / ambient level | HomeView, SoundView | Noise tray, Noise control screen | Hidden where the model has fewer than two levels |
| Voice detect, timeout, siren detect, ANC with one earbud | MoreView | Controls › Noise control, Home tile | Phase 4 items keep the *Experimental* label |
| Ambient customisation | MoreView | Sound › Ambient sound | Same setter |
| EQ presets, custom 9-band EQ | SoundView | Sound, EQ editor | Editor sends only on "Send this curve"; *Experimental* on Buds4 Pro (slot 6 unverified) |
| Named EQ presets, import/export, A/B | ProfilesView | Sound › Presets | Same `pinna-eq-presets/1` format; rename = save under new name + delete |
| Listening profiles | ProfilesView | Home chips, Sound › Profiles, editor | Active only while nothing changed since applying |
| Balance | SoundView | Sound | Same 0…32 range |
| Touch lock, tap/hold gestures, pinch-and-hold L/R, noise cycling, calls | TouchView | Controls › Gestures | 12-byte Buds4 Pro layout stays lab-only; swipe only on models that support it |
| In-ear detection, game mode, edge volume, seamless, neck stretch | MoreView | Controls | Shown only where the model has them |
| Find earbuds | HomeView | Controls › Find earbuds | Same toggle |
| Battery history, estimates | BatteryHistoryView | Battery, Battery history | Same `BatteryStats`; no health, cycles or charging state |
| Low battery alert, Live Activity | MoreView | Battery, Settings › Notifications | Same keys `pinna.lowBatteryAlert`, `pinna.liveActivity` |
| Home layout | HomeEditorView | Settings › Appearance › Home layout | Same key `pinna.home.cards`; Profiles introduced once |
| Onboarding | OnboardingView | `OnboardingScreen` | Same key `pinna.onboarded`: no repeat |
| Compatibility lab | FeatureTestView | Settings › Developer Mode › Hardware lab | All tests kept; restore on leave; experimental and lab-only tests need *Allow unverified commands*, each asks before sending |
| Diagnostics: copy, share, anonymised share, GitHub report, Clear saved settings | DiagnosticsView | Settings › Diagnostics | Nothing uploaded automatically |
| About, supported models, thanks | AboutView | Settings › About, Licences | Pinna MIT licence shown in full; Inter Tight OFL in `LICENSES/` |
| Widgets (battery, noise, buds) | PinnaWidgets | Restyled | Same kinds `io.github.zasaonsk.pinna.*` |
| Control Center controls | PinnaWidgets | Restyled | Same kinds `…control.anc/.ambient/.off/.adaptive` |
| App Intents / Shortcuts | NoiseIntents, WidgetIntents | Unchanged | Phrases use `.applicationName`, so they say Auralis |

## Data and identity

| Item | State |
| --- | --- |
| Bundle IDs, App Group, entitlements, signing (`Config/`) | Unchanged |
| UserDefaults keys | All existing keys unchanged. New local preferences: `auralis.activeProfile`, `auralis.developerMode`, `auralis.allowUnverified`, `auralis.finish`, `auralis.appearance`, `auralis.home.profilesIntroduced`; scene storage `auralis.tab` |
| Stored formats (settings, profiles, presets, history, lab results) | Unchanged. No migration |
| Widget kinds, control kinds, intents | Unchanged |
| Display name | `Pinna Custom` → `Auralis` (app and widget) |
| URL scheme | New: `auralis://` (none existed before) |

## Non-presentation edits

| File | Change | Why | Revert |
| --- | --- | --- | --- |
| `project.yml` | Display name, Bluetooth usage text, `CFBundleURLTypes` | Branding, deep links | Revert the branding commit |
| `Sources/App/LiveBattery.swift` | Fallback activity name `"Pinna"` → `"Auralis"` | Visible string | One-line revert |
| `Sources/Resources/*/InfoPlist.strings` | App name in the Bluetooth permission text | Visible string | Revert the branding commit |
| `.github/workflows/verify.yml`, `build.yml` | Display-name assertions expect Auralis; Auralis tests added | CI matches the new name | Revert the tests commit |
