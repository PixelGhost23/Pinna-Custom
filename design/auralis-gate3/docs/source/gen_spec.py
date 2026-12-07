#!/usr/bin/env python3
"""Single source for the Gate 3 specification.

Writes, from the content below:
  docs/AURALIS_GATE3_SPEC.md          the whole specification
  docs/spec/*.md                      one file per topic (mapping, components, motion, ...)
  prototype/src/G3Spec.dc.html        the specification board on the design canvas
Run: python3 docs/source/gen_spec.py   (Python 3.8+, no packages)
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
DOCS = os.path.join(HERE, '..')
PROJ = os.path.join(HERE, '..', '..', 'prototype', 'src')

def T(cols, rows, grid=None):
    return {'type': 'table', 'cols': cols, 'rows': rows, 'grid': grid or ' '.join(['minmax(0,1fr)'] * len(cols))}
def Ls(items):
    return {'type': 'list', 'items': items}
def P(text):
    return {'type': 'para', 'text': text}

S = []

S.append({'id': 'scope', 'title': '1 · Scope and what is real', 'intro': 'This gate delivers a design and a reference implementation in HTML. The iOS app, its Bluetooth stack, protocol decoders, bundle identifier, signing and saved data are untouched. The Phase 4 branch and the branding branch were only read.', 'blocks': [
    T(['Area', 'In the prototype', 'In the iOS app after approval'], [
        ['Bluetooth link, battery, volume', 'Simulated by a local state model. The simulator panel changes connection, battery age, case reporting and volume.', 'BudsController (unchanged): LinkState, BatteryLevels, BatteryMerge freshness, VCS volume.'],
        ['Settings writes', '“Sending…” then “Sent to earbuds”, refused with a toast when not connected. Nothing leaves the browser.', 'SettingsStore (unchanged) through BudsController.send and CommandSafety. Writes have no acknowledgement over LE, so the UI says “Sent”, never “Applied”.'],
        ['Hardware-reported values', 'Battery L/R/case and volume, each with its age. Shown greyed with “Last known” after 2 min.', 'Only BatteryMerge readings and VCS volume. Everything else is a requested value from SettingsStore.values.'],
        ['Profiles, EQ presets, history, lab', 'In-memory sample data, Empty data and Reset in the simulator.', 'ProfileStore, EQPresetLibrary, BatteryHistoryStore, CompatibilityLab (unchanged formats, unchanged keys).'],
        ['Widgets, Live Activity, Control Center', 'Static renders on the Integrations board.', 'Existing targets, restyled. Same kinds, same intents, same App Group.'],
    ], 'minmax(0,0.8fr) minmax(0,1.3fr) minmax(0,1.5fr)'),
]})

S.append({'id': 'tokens', 'title': '2 · Design system: tokens', 'intro': 'One accent, Signal Cyan, used for selection and primary actions. Amber means experimental or low. Red only for destructive actions and errors. Contrast measured against the surface each colour sits on.', 'blocks': [
    T(['Token', 'Dark', 'Light', 'Use', 'Contrast (dark / light)'], [
        ['background', {'t': '#0B0C0E', 'c': '#0B0C0E'}, {'t': '#F2F3F5', 'c': '#F2F3F5'}, 'Screen background', '—'],
        ['cell', {'t': '#18191C', 'c': '#18191C'}, {'t': '#FFFFFF', 'c': '#FFFFFF'}, 'Grouped rows, tiles', '—'],
        ['cell2', {'t': '#222428', 'c': '#222428'}, {'t': '#EEF0F2', 'c': '#EEF0F2'}, 'Round buttons, chips, segment track', '—'],
        ['label', {'t': '#F2F4F5', 'c': '#F2F4F5'}, {'t': '#121417', 'c': '#121417'}, 'Primary text', '15.9 / 18.5 on cell'],
        ['secondaryLabel', {'t': '#A2AAB1', 'c': '#A2AAB1'}, {'t': '#5E666D', 'c': '#5E666D'}, 'Captions, values', '7.5 / 5.8 on cell'],
        ['tertiaryLabel', {'t': '#848C93', 'c': '#848C93'}, {'t': '#687077', 'c': '#687077'}, 'Stale values, placeholders', '5.2 / 4.8 on cell (raised in the audit)'],
        ['accent', {'t': '#5BD3E3', 'c': '#5BD3E3'}, {'t': '#087482', 'c': '#087482'}, 'Selection, primary buttons, links', '9.9 / 5.5 on cell'],
        ['onAccent', {'t': '#062A2F', 'c': '#062A2F'}, {'t': '#FFFFFF', 'c': '#FFFFFF'}, 'Text on accent', '8.6 / 5.5'],
        ['experimental', {'t': '#F0B45A', 'c': '#F0B45A'}, {'t': '#9A5B00', 'c': '#9A5B00'}, 'Experimental labels, low battery', '9.5 / 5.4 on cell'],
        ['destructive', {'t': '#FF6B5E', 'c': '#FF6B5E'}, {'t': '#C9372C', 'c': '#C9372C'}, 'Delete, errors', '6.3 / 5.2 on cell'],
        ['keyOn', {'t': '#F4F6F7 → #C9CED3', 'c': '#DDE1E4'}, {'t': '#2C3136 → #121417', 'c': '#1F2327'}, 'Selected Material Key (machined metal)', 'Label above 13 : 1'],
    ], 'minmax(0,0.9fr) minmax(0,0.9fr) minmax(0,0.9fr) minmax(0,1.3fr) minmax(0,1.2fr)'),
    P('SwiftUI: one Color asset per token with Any and Dark appearances, plus a High Contrast variant that moves secondary and tertiary one step towards label. Palette in Theme.swift is replaced by these names; Palette.accent stays as the app tint.'),
    T(['Role', 'Size / weight', 'SwiftUI'], [
        ['Tab root title', '34 / Bold', '.navigationTitle with large display mode'],
        ['Navigation title', '17 / Semibold', 'inline display mode'],
        ['Battery and hero numbers', '30–34 / Semibold, tabular', '.system(.largeTitle, weight: .semibold).monospacedDigit()'],
        ['Tile value', '20 / Semibold', '.title3.weight(.semibold)'],
        ['Row label, button', '17 / Regular, Semibold', '.body, .body.weight(.semibold)'],
        ['Section header', '15 / Semibold', '.subheadline.weight(.semibold), sentence case'],
        ['Row subtitle, footnote', '13 / Regular', '.footnote'],
        ['Material Key label, tab label', '13 and 11 / Semibold', '.footnote.weight(.semibold); system tab bar'],
        ['Monospace', 'Developer Mode only', '.footnote.monospaced()'],
    ], 'minmax(0,1fr) minmax(0,1fr) minmax(0,1.6fr)'),
    T(['Spacing and shape', 'Value', 'SwiftUI'], [
        ['Screen margin', '16 pt', '.contentMargins(.horizontal, 16) or List(.insetGrouped)'],
        ['Section gap / header gap', '22 pt / 8 pt', 'VStack(spacing: 22); Section header padding'],
        ['Row height', '52 pt minimum', '.frame(minHeight: 52)'],
        ['Group and tile radius', '22 pt continuous', 'RoundedRectangle(cornerRadius: 22, style: .continuous)'],
        ['Hardware plate radius', '26 pt', 'Same, with an inner highlight stroke'],
        ['Material Keys rail / key', '22 / 17 pt, keys 64 pt tall', 'Custom KeyRail'],
        ['Primary button', '50 pt, radius 16', '.buttonStyle(.borderedProminent).controlSize(.large)'],
        ['Tab bar', 'System floating tab bar (iOS 26), Liquid Glass', 'TabView with Tab(...); no custom bar'],
    ], 'minmax(0,1fr) minmax(0,1fr) minmax(0,1.6fr)'),
]})

S.append({'id': 'nav', 'title': '3 · Navigation architecture', 'intro': 'Five tabs replace Phase 4’s single Home with a settings menu. Each tab keeps its own NavigationStack and path, so switching tabs never loses your place. Sheets are used only for short tasks.', 'blocks': [
    T(['Tab', 'Root', 'Pushed screens (NavigationStack path)', 'Sheets'], [
        ['Home', 'Home', 'Find earbuds, Listening profiles, Devices (from the header)', 'Add earbuds'],
        ['Sound', 'Sound', 'Custom EQ; Saved presets; Listening profiles → Profile editor; Ambient sound', 'Save preset, Rename, Import and export'],
        ['Controls', 'Controls', 'Noise control, Earbud gestures, Find earbuds', '—'],
        ['Battery', 'Battery', 'Battery history, Notifications', '—'],
        ['Settings', 'Settings', 'Devices, Notifications, Appearance, Widgets, Developer → Hardware lab, Diagnostics, About → Licences', 'Add earbuds, Share diagnostics, Export lab results'],
    ], 'minmax(0,0.6fr) minmax(0,0.6fr) minmax(0,2fr) minmax(0,1.2fr)'),
    Ls([
        'enum Route: Hashable { case eqEditor(presetID: UUID?), presets, profiles, profileEditor(UUID?), ambient, noiseSettings, gestures, find, batteryHistory, notifications, devices, appearance, widgets, developer, lab, diagnostics, about, licences }.',
        '@SceneStorage keeps the selected tab. Each tab’s [Route] lives in a small Router observable, so widgets and intents can deep-link (auralis://sound/eq, auralis://controls/find).',
        'The tab bar hides on Custom EQ and Profile editor (.toolbar(.hidden, for: .tabBar)) to give the chart and the form the full height.',
        'Back is the system back button. On iOS 26 that is the circular glass chevron the prototype shows; on iOS 16–18 it is the standard chevron with the previous title.',
        'Onboarding stays a full-screen cover gated by @AppStorage("pinna.onboarded"), so existing users never see it again.',
        'Phase 4’s DevicePickerView sheet and HomeEditorView sheet become Settings › Devices (push) and Settings › Appearance › Home layout (inline).',
    ]),
]})

S.append({'id': 'map', 'title': '4 · Screen-by-screen mapping to Phase 4', 'intro': 'Every Auralis screen, the Phase 4 view it replaces or extends, and what it reads and writes. “Replace” means a new SwiftUI view bound to the same stores; no store, command or decoder changes.', 'blocks': [
    T(['Auralis screen', 'Phase 4 source', 'Action', 'Reads / writes'], [
        ['Home', 'HomeView (HeaderView, ConnectionBanner, BatteryCard, NoiseControlCard, LevelPicker, QuickTiles, VolumeCard, EqualizerCard, MenuLinks)', 'Replace', 'BudsController.state, battery, volume; SettingsStore noise, ambient, voice detect; ProfileStore; HomeLayout'],
        ['Sound', 'SoundView (equalizer grid, balance, calls)', 'Replace', 'SettingsStore equalizer, balance; EqualizerPresets.list(for:)'],
        ['Custom EQ editor', 'CustomEqualizerEditor, ABComparison', 'Replace', 'SettingsStore.setCustomEqualizer; ABComparison; EQPresetLibrary'],
        ['Saved presets', 'EQPresetsView, EQPresetFile', 'Restyle', 'EQPresetLibrary (pinna-eq-presets/1, 40-character names, “(2)” on duplicates)'],
        ['Listening profiles', 'ProfilesView', 'Restyle', 'ProfileStore apply / delete; “changed since applied” by comparing values'],
        ['Profile editor', 'ProfilesView edit sheet', 'Replace (push)', 'ListeningProfile: name, noise, ambient, voice detect, siren, EQ, balance'],
        ['Ambient sound', 'MoreView › AmbientCustomizationSection', 'Move and restyle', 'ambientLevel 0x84, customizeAmbient 0x82 (experimental), sidetone 0x8B'],
        ['Controls', 'MoreView (in-ear, calls, game mode, seamless, one-earbud ANC)', 'Replace', 'SettingsStore toggles; rows from BudsModel.has(_:)'],
        ['Noise control', 'MoreView › Noise control; TouchView › HoldModesRow', 'Move and restyle', 'noiseControls 0x78, touchHoldNoiseModes 0x79, voiceDetect 0x7A, timeout 0x7B, siren 0xDE'],
        ['Earbud gestures', 'TouchView (touch lock, pinch, hold actions, lights)', 'Replace', 'TouchSettings via lockTouchpad 0x90 (7-byte), touchHold 0x92'],
        ['Find earbuds', 'Quick tile; SettingsStore.findingBuds', 'New screen', 'findStart 0xA0 / findStop 0xA1'],
        ['Battery', 'BatteryCard; BatteryHistoryView estimate', 'New tab root', 'BatteryMerge, BatteryEstimate, BatteryStats'],
        ['Battery history', 'BatteryHistoryView, BatteryChart, StatRow', 'Restyle', 'BatteryHistoryStore samples, 24 h / 7 d'],
        ['Notifications', 'MoreView › Battery (Live Activity, low battery alert)', 'Move and restyle', 'LiveBattery.enabledKey, BatteryAlerts, notification authorisation'],
        ['Settings', 'MenuLinks, MoreView', 'New tab root', 'Navigation only'],
        ['Devices', 'DevicePickerView, DeviceRow, SignalBars', 'Replace (push)', 'BudsController.nearby, selected device'],
        ['Appearance', 'HomeEditorView, theme setting', 'Replace', 'Theme preference, HomeLayout order and hidden cards, earbud finish'],
        ['Widgets & integrations', 'MoreView › Shortcuts & Control Center', 'Replace', 'Informational; WidgetSync'],
        ['Developer Mode', 'DeviceView (InfoRow, log)', 'New screen', 'Reported vs requested table; CommandSafety lists; recent log'],
        ['Hardware lab', 'FeatureTestView, LabResultsFile', 'Restyle', 'CompatibilityLab LabSession, LabRecord, outcomes, anonymised export'],
        ['Diagnostics', 'DiagnosticsView, LogExport, AnonymizedLogExport', 'Restyle', 'BLEDiagnostics, DiagnosticsSanitizer'],
        ['About', 'AboutView, LogoMark', 'Restyle', 'AppInfo version, credits'],
        ['Open-source licences', 'AboutView licence text', 'Split out', 'LICENSE (MIT, Pinna), font licences'],
        ['Onboarding', 'OnboardingView', 'Restyle', '@AppStorage("pinna.onboarded")'],
    ], 'minmax(0,0.9fr) minmax(0,1.6fr) minmax(0,0.7fr) minmax(0,1.8fr)'),
]})

S.append({'id': 'comp', 'title': '5 · SwiftUI component specs', 'intro': 'New views live in Sources/UI/Auralis/. Each takes plain values and closures, so it previews without Bluetooth. The prototype class is listed so the two can be compared side by side.', 'blocks': [
    T(['Component', 'Prototype', 'SwiftUI shape', 'Behaviour and accessibility'], [
        ['AuralisTabView', 'tabs, tab', 'TabView(selection:) { Tab(...) { NavigationStack(path:) } }', 'System tab bar; no badges'],
        ['HardwarePlate', 'plate + G3Bud / G3Case', 'Grid of three BatteryColumn; case dims when not reported', 'Each column is one element: “Left earbud, 78 percent, updated just now”'],
        ['BatteryColumn', 'bL, bCase, bR', 'Image, Text(number), Capsule bar, caption', 'Stale: tertiary colour and “Last known”. Missing: “—” and “Not reported”'],
        ['ConnectionBanner', 'cb', 'Card with optional ProgressView and button', '.accessibilityElement(children: .combine); announces state changes'],
        ['MaterialKeys', 'keys / key', 'HStack of four KeyButton in a recessed rail; the selected key is metal', 'Picker semantics with .isSelected; .sensoryFeedback(.selection)'],
        ['LevelSteps', 'steps / step', 'Five segments, tap to set', '.accessibilityAdjustableAction; value “3 of 5”'],
        ['ProfileChips', 'profChips, chip', 'Horizontal ScrollView of chips plus New', 'A chip is selected only while values still match the profile'],
        ['QuickTile', 'tile, tl, tv', 'Button or group: label, value, accessory', 'At least 104 pt high; the whole tile is the hit area'],
        ['EQCurveChart', 'eqEditor svg', 'Swift Charts LineMark + PointMark, nine bands, −10…+10', 'Drag through .chartOverlay; each band also adjustable for VoiceOver'],
        ['BandStrip and stepper', 'band, rnd', 'Nine band buttons and 44 pt − / + buttons', 'Selected band announced with frequency and gain'],
        ['ABSwitch', 'seg (A/B)', 'Picker(.segmented)', '“Your curve” and the reference preset'],
        ['SettingsRow / ToggleRow', 'row, rl, rs, sw', 'LabeledContent and Toggle in List(.insetGrouped)', 'Experimental appears in the subtitle in amber, not as a pill'],
        ['ExperimentalLabel', 'amber text', 'Text("Experimental").foregroundStyle(.experimental)', 'Read as part of the row label'],
        ['SentStatus', 'sentTxt', 'Text in the section header, .contentTransition(.opacity)', 'Announced politely'],
        ['Toast', 'toast', 'Capsule overlay above the tab bar, 1.9 s', 'AccessibilityNotification.Announcement'],
        ['LowBatteryBanner', 'banner', 'Local notification, shown in the foreground with .banner', 'System banner, not custom'],
        ['Sheets', 'sheet', '.sheet with .presentationDetents([.medium, .large])', 'Cancel leading, action trailing'],
        ['Alerts', 'alert', '.alert with a cancel and a default action', 'Allow unverified commands, delete, restore lab'],
        ['BudArt / CaseArt', 'G3Bud, G3Case', 'Vector asset (PDF, preserve vector data) per finish and side', 'Decorative: .accessibilityHidden(true)'],
    ], 'minmax(0,0.9fr) minmax(0,0.7fr) minmax(0,1.6fr) minmax(0,1.6fr)'),
    T(['Keep from Phase 4, unchanged', 'Why'], [
        ['BudsController, SettingsStore, BudsCommand, CommandSafety, FrameCodec', 'Bluetooth, protocol and write safety. Not touched.'],
        ['AdvertisementDecoder, AdvertisementGate, BatteryMerge, LowBatteryWatch, EarbudIdentityPolicy, TokenAssociation', 'Battery and identity decoding, the part verified on hardware.'],
        ['BudsModel and Feature', 'Drives every capability gate in the new UI.'],
        ['ProfileStore, EQPresetLibrary, ListeningProfile, ABComparison, BatteryHistoryStore, CompatibilityLab', 'Saved user data keeps its keys and formats.'],
        ['WidgetSync, SharedState, LiveBattery, BatteryActivityAttributes, NoiseIntents, WidgetIntents, NoiseModeOption', 'Widgets, Live Activity and intents keep their kinds and App Group.'],
        ['DiagnosticsSanitizer, BLEDiagnostics, localisation (12 languages)', 'Privacy and localisation. New strings are added to all 12 tables.'],
    ], 'minmax(0,1.6fr) minmax(0,1fr)'),
]})

S.append({'id': 'state', 'title': '6 · State management and mock data', 'intro': 'The prototype keeps one state object. The app keeps its existing ObservableObjects and adds a thin adapter for the views. No store gains new responsibilities.', 'blocks': [
    T(['Prototype state', 'App source of truth', 'Kind'], [
        ['conn (connected, connecting, disconnected, btoff, denied, none)', 'BudsController.state (LinkState) and CBManager authorisation', 'Reported'],
        ['bat.L / R / C, batAge, caseMissing', 'BudsController.battery via BatteryMerge (isFresh, 2 min)', 'Reported'],
        ['vol', 'BudsController.volume (VCS)', 'Reported'],
        ['noise, amb, vd, vdT, siren, ambCustom', 'SettingsStore.values', 'Requested'],
        ['eq, bands, balance', 'SettingsStore.values: equalizer, customEqualizer, balance', 'Requested'],
        ['gs (gestures), inEar, ancOne, sidetone, seamless, game', 'SettingsStore.values / TouchSettings', 'Requested'],
        ['presets, profiles, activeProfile', 'ProfileStore (library, profiles)', 'Local'],
        ['histRange, history', 'BatteryHistoryStore', 'Local'],
        ['dev, unv, lab', 'Developer flags in UserDefaults; CompatibilityLab', 'Local'],
        ['homeOrder, homeHide, appearance, finish', 'HomeLayout; @AppStorage', 'Local'],
        ['sending / sent', 'BudsController.lastSendOK, lastError', 'Transient'],
        ['tab, stacks, sheet, alert, toast', 'Router and view @State', 'Transient'],
    ], 'minmax(0,1.4fr) minmax(0,1.6fr) minmax(0,0.5fr)'),
    Ls([
        'AuralisModel (new, @MainActor ObservableObject) subscribes to BudsController and SettingsStore and derives view values: fresh or stale captions, profile match, sent status. It never calls CoreBluetooth; actions forward to the existing SettingsStore methods.',
        'Previews: AuralisModel.preview(scenario:) builds the same values from fixtures that match the prototype seed (Office profile active, Dynamic EQ, battery 78 / 74 / 52, three presets, four profiles). Scenarios mirror the prototype: disconnected, reconnecting, stale, nocase, low, btoff, denied, none, empty, dev.',
        'Reported values are drawn with their age and greyed when stale. Requested values are drawn as the user set them, with a “Sent” status. In Developer Mode the two sit side by side, labelled.',
        'Capability gating: every control is wrapped in if model.has(.feature). The prototype shows Buds4 Pro; the same views render ANC strength (Buds3 Pro, 5 levels), Lights (Buds3 Pro), Double-tap edge volume and Neck stretch where the model has them.',
        'Experimental features follow BudsModel.experimentalFeatures (siren detect, voice detect timeout, ambient customisation) plus the custom EQ slot index. Lab-only commands (ANC strength on Buds4 Pro, 12-byte touch, swipe, adaptive EQ and volume) need Developer Mode and the confirmed “Allow unverified commands”.',
    ]),
]})

S.append({'id': 'motion', 'title': '7 · Motion specs', 'intro': 'Short, physical and quiet. Every animation has a Reduce Motion fallback that keeps the state change and drops the movement.', 'blocks': [
    T(['Interaction', 'Prototype', 'SwiftUI', 'Reduce Motion'], [
        ['Push / pop', 'pushIn .38 s, cubic-bezier(.32,.72,0,1)', 'System NavigationStack transition', 'System cross-fade'],
        ['Sheet', 'sheetUp .42 s', '.sheet with detents', 'System'],
        ['Material Key select', 'background .2 s, press scale', '.animation(.snappy(duration: 0.25)), .scaleEffect(pressed ? 0.97 : 1), .sensoryFeedback(.selection)', 'No scale; colour only'],
        ['Ambient step / EQ point', 'transition .25 s', '.animation(.smooth(duration: 0.25), value:)', 'Instant'],
        ['EQ drag', 'Point follows the finger in 0.5 dB steps', 'DragGesture in chartOverlay; .sensoryFeedback(.increase / .decrease) at each whole dB', 'Unchanged'],
        ['Switch', '.25 s', 'Toggle', 'System'],
        ['Toast', 'riseIn .3 s, held 1.9 s', '.transition(.move(edge: .bottom).combined(with: .opacity))', 'Opacity only'],
        ['Low battery banner', 'dropIn .45 s', 'System notification banner', 'System'],
        ['Alert', 'pop .25 s', '.alert', 'System'],
        ['Reconnecting', 'spin 1 s linear', 'ProgressView()', 'System'],
        ['Find earbuds ring', 'Expanding ring on the buds', 'PhaseAnimator scale and opacity, 1.2 s', 'Static highlighted ring'],
        ['Sent status', 'Text swap, 1.8 s', '.contentTransition(.opacity)', 'Instant'],
        ['Battery numbers', '—', '.contentTransition(.numericText())', 'Instant'],
    ], 'minmax(0,0.9fr) minmax(0,1fr) minmax(0,1.8fr) minmax(0,0.8fr)'),
]})

S.append({'id': 'assets', 'title': '8 · Production asset inventory', 'intro': 'All art is original vector work, with no Samsung imagery. Icons use SF Symbols wherever one exists, so they scale with Dynamic Type and follow the text weight.', 'blocks': [
    T(['Asset', 'Format', 'Variants', 'Used on'], [
        ['App icon (A finished as D)', '1024 px PNG in the AppIcon set, with iOS 18 dark and tinted variants', 'Light, Dark, Tinted', 'Home Screen, About, onboarding, Live Activity'],
        ['Mark (no tile)', 'PDF vector, template', 'Monochrome with accent dot', 'Launch screen, About'],
        ['Earbud, left and right', 'PDF vector from G3Bud', 'Graphite, Silver × L, R × normal, dim', 'Home, Battery, Gestures (with pinch highlight), Find, Appearance, widgets'],
        ['Case, open with buds', 'PDF vector from G3Case', 'Graphite, Silver × normal, dim', 'Home, Battery, Appearance, onboarding, widgets'],
        ['Pinch zone highlight', 'SwiftUI shape overlay', 'Accent', 'Earbud gestures'],
        ['Noise mode glyphs', 'Custom SF Symbol templates (.svg)', 'Off, Ambient, Adaptive, ANC', 'Material Keys, widgets, Control Center'],
        ['Other glyphs', 'SF Symbols', 'slider.vertical.3, hand.tap, battery.75percent, gearshape, earbuds, bell, location.viewfinder, wrench.and.screwdriver, waveform.path.ecg', 'Tabs, rows'],
        ['Widget backgrounds', 'containerBackground colours', 'Light, Dark, tinted, clear', 'All widgets'],
    ], 'minmax(0,1fr) minmax(0,1.2fr) minmax(0,1.2fr) minmax(0,1.4fr)'),
]})

S.append({'id': 'keep', 'title': '9 · Feature-preservation checklist', 'intro': 'Every user-facing Phase 4 capability and where it lives in Auralis. Status follows FEATURE_COMPATIBILITY_MATRIX.md: nothing is shown as working that the matrix doesn’t verify, and only battery is verified on hardware.', 'blocks': [
    T(['Phase 4 feature', 'Auralis location', 'Kept as'], [
        ['Battery L/R/case, fresh vs last known', 'Home plate, Battery tab', 'Reported, with age'],
        ['Battery history, drain per hour, time left, low alert at 15 %', 'Battery, Battery history, Notifications', 'Kept'],
        ['Earbud volume (read and set)', 'Home Volume tile', 'Reported and requested'],
        ['Noise control Off / ANC / Ambient / Adaptive', 'Home Material Keys, Controls › Noise control, widgets, Control Center', 'Kept'],
        ['Ambient level (5 on Buds4 Pro)', 'Home tray, Ambient sound', 'Kept'],
        ['ANC strength (models with levels)', 'Noise control; hidden on Buds4 Pro (0 levels); lab test', 'Gated by model'],
        ['Voice detect, its timeout, siren detect', 'Home tray and tile, Noise control', 'Voice detect kept; timeout and siren Experimental'],
        ['Customise ambient (L/R, tone)', 'Ambient sound', 'Experimental'],
        ['ANC with one earbud', 'Controls › Wearing', 'Kept'],
        ['Ambient sound during calls (sidetone)', 'Controls › Calls, Ambient sound', 'Kept'],
        ['Pinch-and-hold noise cycle per side', 'Noise control, Earbud gestures', 'Kept'],
        ['Touch lock and pinch actions (7-byte)', 'Earbud gestures', 'Kept; 12-byte and swipe stay lab only'],
        ['Hold action L/R (assistant, noise, volume)', 'Earbud gestures', 'Kept'],
        ['Lights (Buds3 Pro)', 'Earbud gestures, Lights section when the model has .lighting', 'Gated by model'],
        ['Equalizer presets', 'Sound, Home EQ tile, profiles', 'Kept'],
        ['Custom nine-band EQ (slot 6), re-sent after noise changes', 'Custom EQ editor', 'Kept, Experimental (slot index unconfirmed)'],
        ['Named EQ presets, import / export, A/B', 'Saved presets, Custom EQ', 'Kept, same file format'],
        ['Audio balance', 'Sound', 'Kept'],
        ['Game mode', 'Controls › Connection', 'Kept, with a note that the effect needs a Samsung phone'],
        ['Seamless switching', 'Controls › Connection', 'Kept'],
        ['Double-tap edge volume, neck stretch (older models)', 'Controls, when the model has the feature', 'Gated by model'],
        ['In-ear: pause when removed, calls to earbuds', 'Controls › Wearing', 'Kept'],
        ['Find earbuds (start / stop)', 'Controls › Find earbuds, Home tile', 'Kept'],
        ['Listening profiles', 'Home chips, Sound › Listening profiles, Profile editor', 'Kept'],
        ['Home layout (reorder, hide)', 'Settings › Appearance › Home layout', 'Kept'],
        ['Device picker, multiple models', 'Settings › Devices, Add earbuds sheet', 'Kept'],
        ['Hardware lab (per model and firmware, export)', 'Developer › Hardware lab', 'Kept'],
        ['Diagnostics log, anonymised export', 'Settings › Diagnostics', 'Kept'],
        ['Widgets, Lock Screen, Live Activity, Control Center, Shortcuts', 'Integrations board', 'Kept, restyled'],
        ['Onboarding', 'First run', 'Kept, restyled'],
        ['12 localisations', 'All screens', 'Kept; new strings need translation'],
    ], 'minmax(0,1.5fr) minmax(0,1.5fr) minmax(0,1fr)'),
]})

S.append({'id': 'audit', 'title': '10 · Visual and accessibility audit', 'intro': 'Run on the prototype in both appearances at 375, 393 and 440 pt. Fixed items were changed in this gate; open items are requirements for the SwiftUI build.', 'blocks': [
    T(['Check', 'Finding', 'Status'], [
        ['Text contrast', 'Tertiary text was 4.1 : 1 (dark, on cell) and 3.0 : 1 (light). Raised to #848C93 / #687077: 5.2 and 4.8 : 1.', 'Fixed'],
        ['Accent contrast', 'Light accent #087482 is 5.5 : 1 on white; dark accent 9.9 : 1. Text on accent is at least 5.5 : 1.', 'Pass'],
        ['Colour alone', 'Selected keys and chips also change fill and weight; low battery also changes the caption; experimental is a word, not only a colour.', 'Pass'],
        ['Text size', 'Nothing below 11 pt, and 11 pt only for tab labels (system). No monospace on consumer screens.', 'Pass'],
        ['Touch targets', 'Rows, keys, tiles and chips are at least 44 pt. Round ± buttons and Home layout arrows are 36 pt visually.', 'Open: extend the hit area to 44 pt with .contentShape'],
        ['VoiceOver labels', 'Battery columns, keys (radio), switches, steps, bands and the stepper are labelled in the prototype.', 'Pass; port the labels one to one'],
        ['VoiceOver order', 'Header, banner, then Home sections in the user’s Home layout order.', 'Pass'],
        ['Announcements', 'Sent status and toasts are polite live regions.', 'Pass; use AccessibilityNotification'],
        ['Dynamic Type', 'HTML can’t prove it.', 'Open: tiles stack to one column and keys become a list at accessibility sizes'],
        ['Reduce Motion', 'All keyframes and transitions are off under prefers-reduced-motion.', 'Pass'],
        ['Reduce Transparency, Increase Contrast', 'The glass nav and tab bar need solid fallbacks.', 'Open: system materials handle this'],
        ['Consistency', 'One accent; amber only for experimental and low; red only destructive. No decorative gradients outside the hardware plate and the metal key.', 'Pass'],
        ['Honesty', 'Custom EQ was locked behind Developer Mode, hiding a Phase 4 feature. It is now available with an Experimental label.', 'Fixed'],
        ['Honesty', '“Sent”, never “Applied”, because LE writes have no acknowledgement. Stale battery is greyed with its age.', 'Pass'],
        ['Feature coverage', 'Home layout (reorder and hide) from Phase 4 was missing. Added to Appearance.', 'Fixed'],
        ['Empty and error states', 'Every list and connection state has copy and one action (States board).', 'Pass'],
    ], 'minmax(0,0.8fr) minmax(0,2.2fr) minmax(0,1fr)'),
]})

S.append({'id': 'a11y', 'title': '11 · Accessibility requirements', 'intro': 'Requirements for the SwiftUI build. The prototype already meets the ones HTML can show; the rest must be verified on device.', 'blocks': [
    T(['Requirement', 'How', 'Verified in prototype'], [
        ['WCAG AA text contrast in both appearances', 'Token pairs at or above 4.5 : 1 (docs/test-results/contrast.json)', 'Yes, 24 of 24 pairs'],
        ['Touch targets of at least 44 × 44 pt', '.contentShape(Rectangle()) and padding on 36 pt round buttons and reorder arrows', 'Partly: rows, keys, tiles, chips'],
        ['Every control labelled for VoiceOver', 'Port the prototype aria-labels one to one; battery columns read as one element', 'Yes'],
        ['Selection and switch state announced', 'Material Keys and segments: .isSelected; switches: Toggle', 'Yes (role=radio, role=switch)'],
        ['Adjustable controls', 'Ambient steps, EQ bands, balance: .accessibilityAdjustableAction', 'Stepper and band buttons present'],
        ['Status changes announced', 'Sent status, connection banner, toasts: AccessibilityNotification.Announcement', 'Yes (polite live regions)'],
        ['Dynamic Type up to AX5', 'Text styles only; tiles stack to one column and keys become a list at accessibility sizes', 'No: verify on device'],
        ['Reduce Motion', 'Drop movement, keep state changes (see Motion specs)', 'Yes'],
        ['Reduce Transparency and Increase Contrast', 'System materials; High Contrast colour variants', 'No: verify on device'],
        ['Not colour alone', 'Selection changes fill and weight; experimental and low battery use words', 'Yes'],
        ['Bold Text, Button Shapes, Smart Invert', 'System controls; earbud art marked .accessibilityIgnoresInvertColors', 'No: verify on device'],
        ['Localisation', 'All new strings in the 12 existing Localizable.strings tables; layouts tested with German and Russian lengths', 'No'],
    ], 'minmax(0,1.2fr) minmax(0,1.8fr) minmax(0,0.9fr)'),
]})

S.append({'id': 'integrations', 'title': '12 · Native iOS integrations', 'intro': 'All of these already exist in Phase 4 and keep their widget kinds, intents and App Group. Gate 3 restyles them only. Designs are on the Integrations board (screenshots/boards/G3Integrations.png).', 'blocks': [
    T(['Surface', 'Phase 4 implementation', 'Auralis design', 'Limits'], [
        ['Home Screen widgets', 'BatteryWidget (small), NoiseWidget (small, medium), BudsWidget (medium, large)', 'Battery bars with age; noise keys; buds art with three readings; large adds profiles', 'Reads the App Group snapshot; refresh on the system budget; no Bluetooth in widgets'],
        ['Interactive buttons', 'WidgetSetNoiseModeIntent, SetNoiseCancellingIntent', 'Keys in widgets run the existing intents', 'iOS 17+; if not connected, show last known mode and open the app'],
        ['Lock Screen', 'BatteryWidget accessory families', 'Circular gauge, rectangular L/R/C, inline text', 'Monochrome vibrant rendering'],
        ['Live Activity and Dynamic Island', 'BatteryLiveActivity, LiveBattery.sync', 'Compact, minimal, expanded with noise keys; Lock Screen banner', 'Starts only while open and connected; stale (dimmed) after disconnect; iOS ends it after 8 h'],
        ['Control Center', 'NoiseCancellingControl, AmbientControl, AdaptiveControl, NoiseOffControl', 'Toggle plus three buttons with the Auralis glyphs', 'iOS 18+'],
        ['Shortcuts and Siri', 'PinnaShortcuts, SetNoiseModeIntent, ToggleNoiseCancellingIntent', 'Unchanged phrases', 'Runs in the app process; needs the Bluetooth link'],
        ['Launch and onboarding', 'UILaunchScreen generation, OnboardingView', 'Static launch with the mark; three onboarding steps before the system Bluetooth prompt', 'No launch animation is possible'],
        ['App icon', 'AppIcon set', 'Light, Dark and Tinted variants from the branding branch', 'User picks the style in Home Screen settings'],
        ['Identifiers and signing', 'PINNA_BUNDLE_ID, PINNA_APP_GROUP, Pinna.entitlements', 'Unchanged', 'No new entitlements'],
    ], 'minmax(0,0.8fr) minmax(0,1.3fr) minmax(0,1.4fr) minmax(0,1.4fr)'),
]})

S.append({'id': 'build', 'title': '13 · Implementation order after approval', 'intro': 'Proposed only. Nothing starts until you approve the prototype.', 'blocks': [
    Ls([
        'A new branch from claude/phase4-buds4pro-features. Nothing merges into it, or into the branding branch, without your say-so.',
        'Tokens, Color assets and components with previews (no behaviour change).',
        'AuralisModel adapter and fixtures, with unit tests in the existing Tests target.',
        'TabView shell with Home, then Sound, Controls, Battery and Settings, one screen at a time, each on the same stores.',
        'Widgets, Live Activity and Control Center restyle (same kinds and intents).',
        'Localisation of new strings in all 12 languages; an accessibility pass on device; screenshots in both appearances.',
        'Build with the existing GitHub workflows (build.yml, verify.yml). Signing and identifiers are not edited.',
    ]),
]})


def cell_txt(c):
    return c['t'] if isinstance(c, dict) else c

md = ['# Auralis — Gate 3 specification', '', 'Companion for Galaxy Buds4 Pro. Generated from the same source as the G3Spec canvas board.', '']
for s in S:
    md += ['## ' + s['title'], '', s['intro'], '']
    for b in s['blocks']:
        if b['type'] == 'table':
            md.append('| ' + ' | '.join(b['cols']) + ' |')
            md.append('|' + '---|' * len(b['cols']))
            for r in b['rows']:
                md.append('| ' + ' | '.join(cell_txt(c).replace('|', '\\|') for c in r) + ' |')
            md.append('')
        elif b['type'] == 'list':
            md += ['- ' + i for i in b['items']] + ['']
        else:
            md += [b['text'], '']
open(os.path.join(DOCS, 'AURALIS_GATE3_SPEC.md'), 'w').write('\n'.join(md) + '\n')

SPLIT = {'scope': 'SCOPE', 'tokens': 'DESIGN_TOKENS', 'nav': 'NAVIGATION', 'map': 'SCREEN_MAPPING', 'comp': 'COMPONENTS',
         'state': 'STATE_AND_MOCK_DATA', 'motion': 'MOTION', 'assets': 'ASSET_INVENTORY', 'keep': 'FEATURE_PRESERVATION',
         'audit': 'VISUAL_AUDIT', 'a11y': 'ACCESSIBILITY', 'integrations': 'NATIVE_INTEGRATIONS', 'build': 'IMPLEMENTATION_ORDER'}
os.makedirs(os.path.join(DOCS, 'spec'), exist_ok=True)
for s in S:
    out = ['# Auralis Gate 3 — ' + s['title'].split(' · ', 1)[1], '', '_Part of [AURALIS_GATE3_SPEC.md](../AURALIS_GATE3_SPEC.md). Generated by docs/source/gen_spec.py; edit that file, not this one._', '', s['intro'], '']
    for b in s['blocks']:
        if b['type'] == 'table':
            out.append('| ' + ' | '.join(b['cols']) + ' |')
            out.append('|' + '---|' * len(b['cols']))
            for r in b['rows']:
                out.append('| ' + ' | '.join(cell_txt(c).replace('|', '\\|') for c in r) + ' |')
            out.append('')
        elif b['type'] == 'list':
            out += ['- ' + i for i in b['items']] + ['']
        else:
            out += [b['text'], '']
    open(os.path.join(DOCS, 'spec', SPLIT[s['id']] + '.md'), 'w').write('\n'.join(out))


def norm(s):
    out = []
    for b in s['blocks']:
        nb = {'isTable': b['type'] == 'table', 'isList': b['type'] == 'list', 'isPara': b['type'] == 'para', 'grid': '', 'cells': [], 'items': [], 'text': ''}
        if b['type'] == 'table':
            cells = [{'t': c, 'cls': 'sc-h', 'sw': False, 'c': ''} for c in b['cols']]
            for r in b['rows']:
                for c in r:
                    if isinstance(c, dict):
                        cells.append({'t': c['t'], 'cls': 'sc-c', 'sw': True, 'c': c['c']})
                    else:
                        cells.append({'t': c, 'cls': 'sc-c', 'sw': False, 'c': ''})
            nb.update(grid=b['grid'], cells=cells)
        elif b['type'] == 'list':
            nb.update(items=[{'t': i} for i in b['items']])
        else:
            nb.update(text=b['text'])
        out.append(nb)
    return {'id': s['id'], 'title': s['title'], 'intro': s['intro'], 'blocks': out}

data = json.dumps([norm(s) for s in S], ensure_ascii=False)
toc = json.dumps([{'t': s['title']} for s in S], ensure_ascii=False)

board = open(os.path.join(HERE, 'spec_template.html')).read()
board = board.replace('__DATA__', data).replace('__TOC__', toc)
open(os.path.join(PROJ, 'G3Spec.dc.html'), 'w').write(board)
print('ok', len(board), 'bytes;', len(S), 'sections')
