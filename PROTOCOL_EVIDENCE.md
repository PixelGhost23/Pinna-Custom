# Protocol evidence — Galaxy Buds4 Pro (SM-R640)

Every command identifier and payload layout used or proposed by Pinna Custom, with where it
comes from and how strong the evidence is. **Nothing here was invented**: an entry without a
source is listed as unknown. See [FEATURE_COMPATIBILITY_MATRIX.md](FEATURE_COMPATIBILITY_MATRIX.md)
for the per-feature view, and [docs/PROTOCOL.md](docs/PROTOCOL.md) for the frame format and the
Bluetooth LE / RFCOMM split measured on Buds3 Pro.

## Sources

| Key | Source | What it is | Reliability |
| --- | --- | --- | --- |
| **GBC** | [GalaxyBudsClient](https://github.com/timschneeb/GalaxyBudsClient) @ `591e724` (2026-12-07): `Message/SppMessageEnums.cs`, `Message/Encoder/*`, `Model/Specifications/Buds4ProDeviceSpec.cs`, view models | Open-source Windows/Linux client, **talks RFCOMM/SPP**, reads state back | Message IDs: high. Payloads GBC marks "verified against the official Galaxy Buds app": high for SPP. Over LE: **not shown** |
| **GBC-T** | GBC tests `GalaxyBudsClient.Tests/Buds4Pro/*` | A captured Buds4 Pro `EXTENDED_STATUS_UPDATED` (rev. 4) and the `LOCK_TOUCHPAD` acknowledgement | High for what the earbuds *report* (status) over SPP |
| **SAM** | [samsung.com/us … galaxy-buds4-pro](https://www.samsung.com/us/audio-sound/galaxy-buds4-pro/), fetched 2026-12-07 (feature copy, footnotes, FAQ) | Official feature list and device restrictions | Authoritative for *what exists* and *where it is available*; says nothing about the protocol |
| **PIN** | Pinna 1.12.1 (ZASAonSK) `docs/PROTOCOL.md`, `BudsCommand.swift` | Writes over the LE data channel, measured on Buds3 Pro (SM-R630) | Buds3 Pro over LE: high (by ear). Buds4 Pro: not tested before Phase 4 |
| **DEV** | Developer reports (Phase 3 captures, "battery fix works") | SM-R640, fw R640XXU0AZD2, iPhone | High for what was reported; nothing more is inferred |

### What the transport means for every feature

Over Bluetooth LE (the only transport iOS gives a third-party app), the earbuds **execute**
settings written to the Samsung data channel (`A7A48311…`), but **never report** state or
command results back (PIN, firmware analysis of R630; DEV for Buds4 Pro: no status ever seen).
Consequences, for every row below:

- A successful CoreBluetooth write only means the bytes left the iPhone. Whether the earbuds
  applied them can only be judged **by ear or by observable behaviour**.
- Any feature whose *result* comes back as a message (fit test result, in-ear state, current
  settings, charging state, firmware update progress) **requires RFCOMM** and is not possible
  on iOS with public APIs.
- Values that GBC "echoes back" from the status message cannot be echoed by Pinna (see `0x90`).

## Identifiers in use before Phase 4 (unchanged)

All IDs below are named identically in GBC's `SppMessageEnums.cs` (name in the second column).

| ID | GBC name | Payload sent by Pinna | GBC payload | Agreement |
| --- | --- | --- | --- | --- |
| `0x78` | NOISE_CONTROLS | `[0 off, 1 ANC, 2 ambient, 3 adaptive]` | `(byte)NoiseControlMode` | ✔ |
| `0x83` | NOISE_REDUCTION_LEVEL | `[level]` (Buds3 Pro 0…4) | bool on older models | Buds4 Pro: **range unknown** (GBC-T status reports `NoiseReductionLevel = 4`) |
| `0x84` | AMBIENT_VOLUME | `[0…levels-1]`, Buds4 Pro 5 levels | `(byte)volume`, `MaximumAmbientVolume = 4` for Buds4 Pro | ✔ (0…4) |
| `0x7A` | SET_DETECT_CONVERSATIONS | `[on]` | bool | ✔ |
| `0x6F` | SET_ANC_WITH_ONE_EARBUD | `[on]` (Buds4 Pro, unpadded) | bool | ✔ for Buds4 Pro |
| `0x86` | EQUALIZER | `[0 off, 1…5 presets, 6 custom]` | `[0 off, preset+1]`; custom = `CustomEqPresetIndex (6) + 1` = **7** | **Conflict on custom: 6 vs 7** — see below |
| `0x89` | CUSTOM_EQUALIZE_SEND | `[9, b1…b9]`, −10…+10 signed | `[count, gains…]` | ✔ |
| `0x8F` | SET_HEARING_ENHANCEMENTS (balance) | `[0…32]`, 16 centre | `(byte)StereoBalance`; GBC-T status `HearingEnhancements = 16` | ✔ |
| `0x8B` | SET_SIDETONE | `[on]` | bool | ✔ |
| `0x85` | ADJUST_SOUND_SYNC (GBC shows it as "Game mode") | `[on]` | bool | ✔ (GBC's `GAME_MODE` `0x87` is unused) |
| `0x6C` | PAUSE_MEDIA_WHEN_ONE_BUD_REMOVED | `[on]` | bool (GBC "auto pause/resume" on Buds4 Pro) | ✔ |
| `0x6E` | SET_CALL_PATH_CONTROL | `[!on]` (inverted) | `!IsCallpathControlEnabled` | ✔ |
| `0x90` | LOCK_TOUCHPAD | `.advanced` 7 bytes for Buds4 Pro | **12 bytes for the Buds4 generation** | **Different layout** — see below |
| `0x92` | SET_TOUCHPAD_OPTION | `[left, right]` | `[left, right]`, map 1 assistant, 2 noise control, 3 volume, 4 Spotify, 5/6 other | ✔ |
| `0x79` | SET_TOUCH_AND_HOLD_NOISE_CONTROLS | `[left mask, right mask]` (`0x08` ANC, `0x04` off, `0x02` adaptive, `0x01` ambient) | Buds4: the same bitmask per side; GBC-T status left `0x9`, right `0xA` | ✔ |
| `0xA0` / `0xA1` | FIND_MY_EARBUDS_START / STOP | — | — | ✔ |
| `0xAF` | SET_SEAMLESS_CONNECTION | `[!on]` | — | ✔ (works only between Samsung-account devices — SAM) |

## Added in Phase 4

| ID | GBC name | Payload | Evidence | Where Pinna uses it |
| --- | --- | --- | --- | --- |
| `0xDE` | UASC_SIREN_DETECT | `[on]` | GBC `NoiseControlPageViewModel` sends `SendRequestAsync(UASC_SIREN_DETECT, bool)` → `[0x00/0x01]`; GBC-T status byte `[52] SirenDetect`; Buds4 Pro spec lists `SirenDetect`; SAM: "Siren Detect … off by default" | Setting (experimental) + lab |
| `0x7B` | SET_DETECT_CONVERSATIONS_DURATION | `[0 = 5 s, 1 = 10 s, 2 = 15 s]` | GBC `VoiceDetectTimeout` switch; status `DetectConversationsDuration`, values > 2 treated as invalid | Setting (experimental) + lab |
| `0x82` | CUSTOMIZE_AMBIENT_SOUND | `[on, left, right, tone]`; left/right 0…2, tone 0…4 | GBC `CustomizeAmbientEncoder` (generic, not Buds4-specific); slider maxima from `AmbientCustomizePageViewModel` (2 unless "extra loud", which Buds4 Pro does not list) and the page (tone max 4); Buds4 Pro spec lists `AmbientCustomize`; GBC-T status has `AmbientCustomVolumeOn/Left/Right/SoundTone` | Setting (experimental) + lab |
| `0xDA` | ADAPTIVE_EQ_CONTROL | `[on]` | GBC `EqualizerPageViewModel`; GBC-T status `[49] AdaptiveEqEnabled`; SAM "Adaptive EQ" | **Lab only** |
| `0xD9` | ADAPTIVE_EQ_VOLUME_CONTROL | `[on]` | GBC sends it for "adaptive volume"; GBC-T status `[50] AdaptiveVolumeEnabled`. `0xC5 SET_ADAPTIVE_VOLUME_ENABLED` exists, but GBC does not send it | **Lab only** |
| `0x90` (12-byte) | LOCK_TOUCHPAD, Buds4 layout | `[0 reserved, 1 master, single, double, triple, hold, call double, call hold, swipe, call double (dup), lighting, quick launch]` | GBC `LockTouchpadEncoder` "verified against the official Galaxy Buds app", GBC-T `LockTouchpadTests`; the 10-byte acknowledgement in GBC-T | **Lab only** (see blocker) |

### Not used (unsafe, or no LE evidence)

| ID | GBC name | Why not |
| --- | --- | --- |
| `0x50` | RESET | Factory reset — destructive |
| `0xB0`–`0xBE` | FOTA_* | Firmware update — out of scope, can brick |
| `0x15`–`0x17`, `0x20`–`0x2A` | HIDDEN_FACTORYINFO_*, DEBUG_* | Factory/debug |
| `0xCF` | RESET_BATTERY_SOC_CYCLE | Modifies battery calibration |
| `0x60`, `0x61` | STATUS_UPDATED, EXTENDED_STATUS_UPDATED | Earbud → host only; writing `0x60` with response dropped the LE link (PIN) |
| `0x9D` / `0x9E` | CHECK_THE_FIT_OF_EARBUDS / _RESULT | The test can be started, but its result only arrives as a message (RFCOMM) |
| `0x7C`, `0xC2`, `0xC3` | SET_SPATIAL_AUDIO, SPATIAL_AUDIO_DATA/CONTROL | 360 Audio needs Samsung's renderer on the phone (SAM); head-tracking data is a stream back to the host |
| `0x64`, `0x0F`, `0xC0`, `0xC1` | SET_HOT_COMMAND, HOT_COMMAND_MANAGE, UPDATE/SET_VOICE_CMD | Built-in voice commands need language packages pushed by Samsung's app |
| `0x97`, `0x66` | SET_VOICE_WAKE_UP, SET_BIXBY_KEYWORD | Bixby/Gemini wake-up — Samsung phone only (SAM) |
| `0x67` | SET_HEARING_TEST_RESULT | "Adjust sound to fit" needs the hearing test result from Samsung's app |

`CommandSafety` (Phase 4) enforces this in code: `BudsController.send` refuses any ID that is
not on an explicit allowlist of settings IDs, so no code path — the lab included — can send
the identifiers above.

## Open conflicts and blockers

### Custom equalizer preset: `6` (Pinna) or `7` (GBC)?

Pinna selects the custom curve with `0x86 [6]` (Buds3 Pro plugin). GBC sends
`preset + 1` with `CustomEqPresetIndex = 6`, i.e. `0x86 [7]`, and decodes custom as status
`EqualizerMode == 7`. Neither was observed on Buds4 Pro over LE. **Not changed**; the lab has a
*Custom preset index* test that sends the same curve with `6` and with `7`, so the developer can
hear which one applies it.

### Custom EQ dropped on noise-control switch (Buds4 Pro only)

GBC (`App.axaml.cs`, `OnNoiseControlUpdate`): "The firmware drops the custom EQ band table on
every noise-control switch … only observed on Buds4 Pro", so GBC re-pushes the curve. Over LE,
Pinna does not see switches made on the earbuds (pinch and hold), only its own. Phase 4 re-sends
the curve and the custom preset after **Pinna's own** noise-mode changes on Buds4 Pro while the
custom preset is selected (experimental; `BudsModel.refreshesCustomEqualizerAfterNoiseChange`).

### 12-byte gesture message (`0x90`) needs two bytes Pinna cannot read

GBC documents that bytes 10 (lighting style) and 11 (quick launch) "must be echoed back
unmodified to avoid resetting the blade light configuration". GBC reads them from the status
message — over RFCOMM. Over LE, Pinna cannot read them. Sending a guess could change the light
style or the double-pinch-and-hold shortcut. Therefore:

- Production gesture settings for Buds4 Pro keep the layout Pinna already used (7-byte
  `advanced`), unchanged.
- The 12-byte layout is encoded and unit-tested (`BudsCommand.earbudsControl`) and offered **only
  in the lab**, with explicit lighting/quick-launch values (`0` and `0`; `QuickLaunchAdvanced = 0`
  is the value in the GBC-T capture, no captured lighting value exists) and a warning.
- If the developer confirms in the lab which layout works, the gesture page can switch.

### Noise-cancelling strength on Buds4 Pro

GBC-T status shows `NoiseReductionLevel = 4`, which suggests levels like Buds3 Pro (0…4), but no
encoder or range for Buds4 Pro exists in GBC. Pinna keeps `ancLevels = 0` for Buds4 Pro (no
slider); the lab has an experimental *Cancelling strength* test with `0x83 [0]` and `[4]`.
