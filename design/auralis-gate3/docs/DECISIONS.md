# Decisions and constraints, Gates 1–3

A record of what the project owner approved, so the design can be continued without the
original conversation.

## Approved direction (Gate 3 brief)

| Topic | Decision |
|---|---|
| Name | **Auralis** (provisional until trademark searches are done) |
| Descriptor | Companion for Galaxy Buds4 Pro |
| App icon | Option A (Aperture Precision) geometry, **finished as D** (machined). Final assets: `assets/brand/`, from branch `claude/vibrant-galileo-6opsh5`, `brand/auralis/` |
| Visual language | **Sculptural Precision** |
| Home | **Precision Hybrid**: hardware plate (left bud, case, right bud) with battery, then noise control, profiles and quick tiles |
| Noise control | **Material Keys**: four keys in a recessed rail; the selected key is machined metal |
| Accent | **Signal Cyan**: #5BD3E3 in Dark, #087482 in Light |
| Type | Native SF Pro (system text styles) |
| Appearance | Light and Dark |
| Navigation | Five tabs: Home, Sound, Controls, Battery, Settings, with 18 secondary screens |

## What Gate 3 asked for

* Home: more realistic original Buds4 Pro illustrations, quick access to profiles restored, no wasted vertical space.
* A native, premium iOS feel: no tiny text, no monospace or command IDs on consumer screens, no repetitive cards,
  needless badges, decorative gradients or inconsistent accents. Technical detail lives in Developer Mode.
* One shared simulated state behind every control; connection, reconnection, error, empty, stale and missing-battery states.
* Simulated behaviour clearly separated from real Bluetooth. Unverified features never shown as working; capability
  gating kept; hardware-reported values kept separate from requested settings.
* Public iOS APIs only, within the existing signing and entitlement limits.

## Corrections made during Gate 3 (checked against Phase 4)

* Custom EQ: Phase 4 already sends the custom nine-band curve (slot 6). The prototype had locked it behind
  Developer Mode; it is available again, labelled Experimental because the slot index is unconfirmed.
* Home layout (reorder and hide Home sections, Phase 4 `HomeLayout`) was missing; it is in Settings › Appearance.
* Tertiary text colour raised to pass WCAG AA in both appearances.

## Standing constraints

* No production iOS changes and no native SwiftUI implementation until the owner approves the complete prototype.
* Don't alter the working Bluetooth implementation, protocol decoders, bundle identifier, signing configuration
  or saved user data.
* Don't modify, overwrite or merge `main`, `claude/phase4-buds4pro-features` or `claude/vibrant-galileo-6opsh5`.
* Don't spend time on alternative names, logos or brand identities, or on competing design concepts unless asked.
* Gate 3 approval so far covers **preserving** the design on `design/auralis-gate3`, not implementing it.
