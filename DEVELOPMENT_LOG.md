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
