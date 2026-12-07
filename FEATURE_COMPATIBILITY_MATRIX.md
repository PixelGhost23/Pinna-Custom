# Feature compatibility matrix — Galaxy Buds4 Pro on iPhone

Target: Galaxy Buds4 Pro, SM-R640, firmware seen R640XXU0AZD2, iPhone, Pinna Custom
(`claude/phase4-buds4pro-features`). Evidence keys (GBC, GBC-T, SAM, PIN, DEV) and every payload
are defined in [PROTOCOL_EVIDENCE.md](PROTOCOL_EVIDENCE.md). Compiled 2026-12-07.

## Status legend

| Status | Meaning |
| --- | --- |
| **VW** Verified working | Confirmed on Buds4 Pro hardware by the developer |
| **IU** Implemented, not tested | In Pinna; the command is known from another model or GBC; not yet checked on Buds4 Pro |
| **PE** Supported by protocol evidence | ID and payload documented (GBC/GBC-T), not in Pinna's settings |
| **EX** Experimental | In Pinna (setting and/or lab) but marked experimental until the lab confirms it on Buds4 Pro |
| **RF** Requires Bluetooth Classic RFCOMM | The feature needs data *from* the earbuds, which they send only over RFCOMM (iOS: not available) |
| **SE** Requires Samsung ecosystem | Samsung says it needs a Galaxy device / One UI / Samsung account |
| **NA** Unsupported by public iOS APIs | No public iOS API can provide it |

Transport for every write is the Samsung LE data channel (`A7A473E9` / write `A7A48311`),
write-without-response. **No response is ever received over LE**, so "Response required" means
*the feature is only useful if the earbuds answer*. "Hardware test" = what the lab asks the
developer to check. Only the battery path is **VW** (DEV, Phase 3: "the battery compatibility fix
works"; left = offset 34 still unconfirmed).

## Noise and ambient

| Feature | Official Samsung (SAM) | Pinna before Phase 4 | Command | Payload (evidence) | Model notes | Response required | iOS feasibility | Hardware test | Risk | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ANC on/off | "Adaptive ANC", ANC 2.0 | Noise card | `0x78` | `[1]` ANC, `[0]` off (PIN, GBC) | Same for all Buds2+ | No | Yes (write) | Hear ANC engage | Low | **IU** |
| Adaptive noise control | "Adaptive Noise Control … off by default" | Noise card (Adaptive) | `0x78` | `[3]` (PIN, GBC `NoiseControlAdaptive`) | Buds3 Pro, Buds4, Buds4 Pro | No | Yes | Adapts to surroundings | Low | **IU** |
| Ambient sound | Ambient mode | Noise card | `0x78` | `[2]` | — | No | Yes | Hear surroundings | Low | **IU** |
| Ambient intensity | — (Wearable setting) | Slider, 5 levels | `0x84` | `[0…4]` (GBC `MaximumAmbientVolume = 4`) | Buds3 Pro 0…4 too | No | Yes | Low vs high audible | Low | **IU** |
| ANC strength | — | Hidden (`ancLevels = 0`) | `0x83` | Range unknown on Buds4 Pro; GBC-T status `NoiseReductionLevel = 4` | Buds3 Pro 0…4 (PIN) | No | Yes | Lab: `[0]` vs `[4]` | Medium (range) | **EX** (lab only) |
| Customize ambient (L/R volume, tone) | — (Wearable "Customize ambient sound") | No | `0x82` | `[on, left 0…2, right 0…2, tone 0…4]` (GBC encoder + UI ranges) | GBC lists `AmbientCustomize` for Buds4 Pro; layout generic | No | Yes | Left/right louder, tone brighter | Medium | **EX** (setting + lab) |
| Voice detect | "Voice Detect … switch to Ambient mode when you're having a conversation" | Toggle | `0x7A` | `[on]` (GBC) | Buds Pro, 2 Pro, 3 Pro, 4 Pro | No | Yes | Speak → ambient | Low | **IU** |
| Voice detect timeout | — (Wearable: 5/10/15 s) | No | `0x7B` | `[0]` 5 s, `[1]` 10 s, `[2]` 15 s (GBC) | GBC-T status field | No | Yes | Time the return to ANC | Low | **EX** (setting + lab) |
| Siren detect | "Siren Detect … automatically switch mode" | No | `0xDE` | `[on]` (GBC; GBC-T status `[52]`) | Buds4 generation | No | Yes | Needs a siren (recording) | Low | **EX** (setting + lab) |
| Noise control with one earbud | — | Toggle | `0x6F` | `[on]`, unpadded for Buds4 Pro (GBC bool; Buds3 Pro padded) | Payload differs per model | No | Yes | One bud in, ANC on | Low | **IU** |
| Ambient sound during calls | — | Toggle | `0x8B` | `[on]` (GBC `SET_SIDETONE`) | — | No | Yes | Hear own voice in a call | Low | **IU** |
| Pinch-and-hold noise cycle (per side) | Pinch and hold | Picker | `0x79` | `[left mask, right mask]`, bits ANC 8 / off 4 / adaptive 2 / ambient 1 (GBC Buds4 branch, GBC-T) | Buds4: bitmask incl. adaptive | No | Yes | Pinch-hold cycles the chosen modes | Low | **IU** |

## Sound

| Feature | Official Samsung (SAM) | Pinna before Phase 4 | Command | Payload (evidence) | Model notes | Response required | iOS feasibility | Hardware test | Risk | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Equalizer presets | 9-band EQ, presets | Picker | `0x86` | `[0]` off, `[1…5]` presets (PIN, GBC) | — | No | Yes | Bass vs treble | Low | **IU** |
| Custom nine-band EQ | "9-Band Equalizer" | Editor | `0x89` + `0x86` | `[9, b1…b9]` −10…+10 (PIN, GBC); select custom `[6]` (PIN) **or `[7]` (GBC)** | Buds4 Pro drops the table on noise switch (GBC) | No | Yes | Lab: index 6 vs 7 | Medium (index conflict) | **IU**; index **EX** |
| Custom EQ kept after noise change | — | No | `0x89` + `0x86` | Re-push after Pinna's own noise change (GBC observation) | Buds4 Pro only | No | Partly: earbud-side switches are invisible over LE | Change mode in app, EQ stays | Low | **EX** |
| Named EQ presets, import/export, A/B | — (app-native) | No | uses `0x89`/`0x86` | — | — | No | Yes (local storage, Files) | A/B audible | Low | **Implemented** (app) |
| Adaptive EQ | "Adaptive EQ/Adaptive ANC", "optimizes sound adaptively" | No | `0xDA` | `[on]` (GBC; GBC-T `[49]`) | Buds4 generation | No | Yes | Subtle, hard to hear | Medium (effect unclear) | **PE** → lab **EX** |
| Adaptive volume / "Volume EQ" | "Volume EQ" (spec list) | No | `0xD9` | `[on]` (GBC sends `ADAPTIVE_EQ_VOLUME_CONTROL`; `0xC5` unused) | Mapping to SAM's name is a hypothesis | No | Yes | Volume steadier in noise | Medium | **PE** → lab **EX** |
| Adapt Sound | — (Wearable) | No | unknown | GBC-T status `[53] AdaptSoundEnabled`, **no encoder anywhere** | — | — | — | — | — | **Unknown** (no evidence) |
| Adjust sound to fit / hearing test | — | No | `0x67` | Needs Samsung's hearing test result | — | Yes (test flow) | No | — | High | **SE** |
| Audio balance | — | Slider | `0x8F` | `[0…32]`, 16 centre (PIN, GBC, GBC-T 16) | — | No | Yes | Left vs right | Low | **IU** |
| Dialogue enhancement | Not named for Buds4 Pro | No | none found | GBC-T has a `CustomizeConversationBoost` status field only | — | — | — | — | — | **Unknown** (no evidence) |
| Loudness normalization | Not a Buds4 Pro feature | No | none | iOS "Sound Check" applies to the Music app only; no API for other apps' audio | — | — | **NA** | — | — | **NA** |
| Hi-Fi 24-bit/96 kHz, SSC UHQ | "24-bit / 96 kHz … Galaxy S26 Series, S25 …" | — | codec | iOS uses AAC / LC3 | — | — | **NA** | — | — | **SE** |
| 360 Audio / head tracking | "only available on Samsung Galaxy smartphones and Galaxy Tab" | No | `0x7C`, `0xC2`/`0xC3` | `[360, head tracking]` (GBC Buds4 branch) | Sensor data streams back | Yes | iOS spatial audio / `CMHeadphoneMotionManager`: Apple and Beats headphones only | — | High | **SE / NA** |
| Game mode | "Gaming Mode" excluded on non-Samsung devices (FAQ) | Toggle | `0x85` | `[on]` (GBC `ADJUST_SOUND_SYNC`) | — | No | Write possible; effect needs a Samsung phone (SAM) | Latency in a game | Low | **IU**, effect **SE** |

## Controls

| Feature | Official Samsung (SAM) | Pinna before Phase 4 | Command | Payload (evidence) | Model notes | Response required | iOS feasibility | Hardware test | Risk | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Pinch controls on/off (single/double/triple/hold, calls) | "Single pinch, Double pinch, Swipe up or down, Pinch and hold" | Toggles (7-byte `advanced`) | `0x90` | Pinna 7-byte; **GBC: 12-byte Buds4 layout** | Bytes 10–11 (lighting, quick launch) must be echoed (GBC) — unreadable over LE | No | Yes (write) | Lab: 7-byte vs 12-byte | **High** (could reset lights / quick launch) | **IU** (7-byte); 12-byte **EX**, lab only |
| Swipe for volume | "Swipe Control" | Not offered for Buds4 Pro | `0x90` byte 8 | 12-byte layout only (GBC) | — | No | Yes | Swipe changes volume | High (as above) | **EX**, lab only |
| Individual L/R pinch-and-hold action | Pinch and hold | Picker | `0x92` | `[left, right]`: 1 assistant, 2 noise control, 3 volume (GBC map) | — | No | Assistant = the phone's assistant; depends on iOS | Hold left vs right | Low | **IU** |
| Built-in voice commands | "speak a command out loud … Galaxy S26 Series" | No | `0x64` etc. | Language packages from Samsung's app | — | Yes | No | — | High | **SE** |
| Bixby / Gemini voice wake-up | "Voice wake-up … phone settings" | No | `0x97` | — | — | — | No | — | — | **SE** |
| Head gestures (nod/shake) | "available on Galaxy devices running One UI 8.5 or later" | No | none in GBC | — | — | — | No | — | — | **SE** |
| In-ear detection: pause when removed | — | Toggle | `0x6C` | `[on]` (GBC auto pause) | — | No | Pause via AVRCP works with iOS | Remove bud → pauses | Low | **IU** |
| In-ear detection: calls to earbuds | — | Toggle | `0x6E` | `[!on]` (GBC call path) | — | No | Yes | In a call, insert a bud | Low | **IU** |
| In-ear state display | — | No | `0x61` status | RFCOMM only (PIN) | — | Yes | No | — | — | **RF** |
| Find earbuds (ring) | SmartThings Find | Start/stop | `0xA0` / `0xA1` | — (PIN, GBC) | — | No | Yes | Loud tone | Low (volume) | **IU** |
| Ring while wearing | — | No | `0xA6` | GBC name only, no payload evidence | — | — | — | — | — | **Unknown** |
| SmartThings Find (location) | "SmartThings Find" | No | — | Samsung account service | — | — | No | — | — | **SE** |
| Seamless / Auto Switch | "Auto Switch … Galaxy devices" | Toggle | `0xAF` | `[!on]` | Samsung-account devices only | No | Write possible; iPhone is not part of Auto Switch | — | Low | **IU**, effect **SE** |
| Lights (blade) | "blade design" | No (Buds3 Pro only) | `0x90` byte 10 | GBC: echoed byte, values unknown | — | — | — | — | High | **Unknown** |

## Battery, device and firmware

| Feature | Official Samsung (SAM) | Pinna | Command | Payload (evidence) | Model notes | Response required | iOS feasibility | Hardware test | Risk | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Battery L/R/case | Battery status | GATT `180F` + advertisement `06` (Phase 3) | — | `2904` roles; adv offsets 33–35 (DEV) | Left = offset 34 hypothesis | Read / advertising | Yes | Left GATT vs offset 34 | Low | **VW** overall (DEV); left mapping open |
| Fresh vs last-known battery | — | Computed (Phase 3), **shown from Phase 4** | — | `BatteryMerge.Reading.isFresh` | — | — | Yes | Stale after 2 min | Low | **Implemented** |
| Charging state | — | No | adv status byte 26? | Meaning unknown; GBC reads charging from the RFCOMM status | — | Yes | Only if the adv byte is decoded | Lab capture | Medium | **RF** (unless decoded later) |
| Battery analytics, alerts | — | History, drain/h, time left, 15 % alert | — | app-native | — | — | Yes | — | Low | **IU**; extensions in roadmap |
| Firmware version | — | GATT `180A` `2A26` | — | read | — | Read | Yes | Shown in Device | Low | **IU** (DEV exports contain R640XXU0AZD2) |
| Firmware update | — | No | `0xB0`–`0xBE` | — | — | Yes | No (RFCOMM; risk of bricking) | Never | — | **Not allowed** |
| Earbud fit test | "Earbud fit test … Good fit" | No | `0x9D` / `0x9E` | Start/stop `[1]/[0]` (GBC); the result is a message | — | **Yes** | No result over LE | — | Medium | **RF** |
| Interpreter, Live Translate, Super Clear Call, SWB | Galaxy AI / Galaxy phones | — | — | — | — | — | No | — | — | **SE** |
| LE Audio / Auracast | LC3 over LE Audio | iOS decides | — | — | — | — | OS-level only | — | — | **NA** (for an app) |

## App-native iOS features (no earbud protocol involved)

| Feature | Existing in Pinna | Public API | Limits | Phase 4 |
| --- | --- | --- | --- | --- |
| Siri & Shortcuts | `ToggleNoiseCancellingIntent`, `SetNoiseModeIntent`, `PinnaShortcuts` | App Intents | Needs the Bluetooth link; intents run in the app process | Roadmap: profile / EQ intents |
| Action Button | Via Shortcuts or the Control | App Intents / ControlWidget | iPhone 15 Pro and later | Documented |
| Focus automations | No | `SetFocusFilterIntent`; Shortcuts "When Focus turns on" automation | Runs when the Focus changes | Roadmap |
| Home Screen widgets | Battery, Noise, Buds | WidgetKit | Data via the App Group snapshot | Existing |
| Lock Screen widgets | Battery (circular, rectangular, inline) | WidgetKit accessory families | — | Existing |
| Live Activity | Battery | ActivityKit | 8 h limit; started only while the app is open | Existing |
| Control Center | ANC toggle, Ambient, Off | `ControlWidget` (iOS 18) | — | Existing |
| Listening profiles | No | Local storage | Applied with writes only; state unverifiable | **Implemented** (model, store, UI) |
| Last connected location | No | Core Location | Location permission; background needs "Always" | Roadmap (opt-in) |
| Improved reconnection | Alternates, state restoration (Phase 3) | CoreBluetooth `bluetooth-central` | iOS decides background scheduling | Roadmap |
| Compatibility lab | Guided test (results lost on close) | Local storage, Files | Writes only; behaviour judged by ear | **Implemented**: per model + firmware, frames, outcomes, anonymized export ([PHASE_4_ROADMAP.md](PHASE_4_ROADMAP.md) §2) |
