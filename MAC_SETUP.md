# Mac setup — build Pinna-Custom with Xcode and run it on your iPhone

Each command below is meant to be run in **Terminal** on your Mac, one block at a time.

## 1. Requirements

- macOS with **Xcode 26** from the App Store (older Xcode also builds; the Liquid Glass look
  needs the Swift 6.2+ / iOS 26 SDK). Open Xcode once and accept the license.
- An Apple ID added in **Xcode → Settings → Accounts** (a free Apple ID works for testing;
  apps signed with it expire after 7 days).
- iPhone with iOS 16 or later and a USB cable (or the same Wi-Fi after the first pairing).
- [Homebrew](https://brew.sh) for XcodeGen.

Check that the command-line tools point at Xcode:

```bash
xcode-select -p
```

It should print `/Applications/Xcode.app/Contents/Developer`. If not:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

## 2. Install XcodeGen

The `.xcodeproj` is generated from `project.yml` and is not in Git.

```bash
brew install xcodegen
```

## 3. Get the code (development branch)

```bash
git clone https://github.com/PixelGhost23/Pinna-Custom.git
```

```bash
cd Pinna-Custom
```

```bash
git checkout claude/auralis-native-implementation
```

## 4. Tell the build your Apple team

Create your private, git-ignored settings file from the example:

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

```bash
open -e Config/Local.xcconfig
```

Replace `ABCDE12345` with your **Team ID**. It is shown in Xcode → Settings → Accounts →
select the team. For a free Apple ID this is your "Personal Team" ID. You can also list the
teams Xcode knows:

```bash
defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null | grep -E 'teamID|teamName'
```

If that prints nothing, use the Xcode Settings screen instead.

## 5. Run the protocol tests (optional, 10 seconds)

The same test binary CI runs:

```bash
swiftc Sources/Protocol/*.swift Sources/App/Localization.swift Tests/main.swift -o /tmp/pinna-tests && /tmp/pinna-tests
```

Expected last line: `Pinna protocol, model and advertisement tests passed`.

The Auralis presentation tests (tokens, navigation, freshness, gating, saved data, assets):

```bash
swiftc Sources/Protocol/*.swift Sources/App/Localization.swift Sources/Shared/AuralisTokens.swift Sources/UI/Auralis/Core/*.swift Tests/Auralis/main.swift -o /tmp/auralis-tests && /tmp/auralis-tests
```

Expected last line: `Auralis presentation tests passed (… checks)`.

## 6. Generate and open the Xcode project

```bash
xcodegen generate
```

```bash
open Pinna.xcodeproj
```

Run `xcodegen generate` again after every `git pull` that changes `project.yml` or adds or
removes files. Your team setting survives because it lives in `Config/Local.xcconfig`.

## 7. Run on the iPhone

1. Connect the iPhone and unlock it. Tap **Trust** if asked.
2. On the iPhone: **Settings → Privacy & Security → Developer Mode → On** (restart required).
3. In Xcode select the **Pinna** scheme and your iPhone as the destination, then **Run** (⌘R).
4. With a free Apple ID, the first launch is blocked until you trust the developer:
   **Settings → General → VPN & Device Management → (your Apple ID) → Trust**.
5. Allow Bluetooth when Auralis asks.

On the `claude/auralis-native-implementation` branch the app installs as **Auralis** (the
Xcode scheme and target are still called *Pinna*) with the same bundle ID
`io.github.pixelghost23.pinnacustom`, so it replaces an earlier Pinna Custom build in place and
keeps its settings, profiles, presets and battery history. It still sits next to an upstream
Pinna install without replacing it.

### Command-line build check (no signing, no iPhone)

```bash
xcodebuild -project Pinna.xcodeproj -scheme Pinna -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Troubleshooting signing

| Message | Fix |
| --- | --- |
| *No account for team* / *Signing requires a development team* | `DEVELOPMENT_TEAM` missing or wrong in `Config/Local.xcconfig`; then `xcodegen generate` again |
| *The app identifier … cannot be registered to your development team* | The bundle ID is taken. Set another one in `Config/Local.xcconfig`, e.g. `PINNA_BUNDLE_ID = io.github.<you>.pinnacustom`; the App Group follows it |
| *App Group … is not available* / your team cannot use App Groups | Last resort: `PINNA_ENTITLEMENTS =` (empty) in `Config/Local.xcconfig`. The app works; widgets and Control Center show no data |
| *Maximum number of apps / App IDs* (free Apple ID) | The app and its widget extension each use an App ID. Delete other sideloaded test apps, or wait 7 days |
| Build fails after `git pull` | `xcodegen generate`, then Product → Clean Build Folder (⇧⌘K) |

## Capturing diagnostics for the Buds4 Pro battery work

See [PROJECT_HANDOFF.md → How to capture diagnostics](PROJECT_HANDOFF.md#how-to-capture-diagnostics-for-p1p3).
In short: **Settings → Diagnostics → Share anonymized / Share** (Auralis; *Device → Diagnostics → Log* in Pinna) exports the log plus the raw Bluetooth
JSON. Save each scenario to `docs/captures/<date>-<scenario>.txt` and commit it:

```bash
git add docs/captures && git commit -m "captures: Buds4 Pro diagnostics" && git push
```

## Baseline tag

The checkpoint before any functional change is commit `83fc1c8`, which `main` still points at.
Create and push the tag from your Mac, because the cloud session could not push tags:

```bash
git tag -a baseline/upstream-1.12.1 83fc1c8 -m "Checkpoint before Buds4 Pro work: upstream Pinna 1.12.1, unmodified"
```

```bash
git push origin baseline/upstream-1.12.1
```

To build the untouched baseline for comparison, check out the tag in a separate worktree. Note
that upstream's App Group would need your own team, so use the development branch for device
testing.
