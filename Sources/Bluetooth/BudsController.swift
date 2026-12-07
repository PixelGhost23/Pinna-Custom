import Foundation
import Combine
import CoreBluetooth
import UIKit

/// Connection state shown to the user.
enum LinkState: Equatable {
    case bluetoothOff
    case unauthorized
    case searching          // looking for the buds
    case connecting
    case ready              // control path available
    case noControlPath      // connected, but this device has no Samsung data path
}

struct BatteryLevels: Equatable {
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var updated: Date?
    /// Roles (`BatteryMerge.left/right/caseRole`) whose value is fresh; the others
    /// are last-known values (see `BatteryMerge.Reading.isFresh`).
    var fresh: Set<Int> = []
    var isEmpty: Bool { left == nil && right == nil && caseLevel == nil }
}

/// A connectable device seen nearby, offered in the device picker.
struct NearbyDevice: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var lastSeen: Date
    var likelyBuds: Bool
    var connectedToPhone: Bool
}

struct LogLine: Identifiable {
    let id = UUID()
    let date: Date
    let text: String
}

/// Owns Bluetooth: finds the user's buds, keeps a GATT link to Samsung's data
/// path, and exposes what the buds really report over BLE:
///
/// * **Control** — settings frames written to `A7A48311` are executed.
/// * **Battery** — Samsung advertisement (0x0075) + Battery Service (`180F`).
/// * **Volume** — LE Audio Volume Control Service (`1844`), live in both directions.
/// * **Model / firmware** — Device Information (`180A`).
///
/// The buds never answer on the data path (`A7A48322`): measured on SM-R630
/// with CCCD = 1 and every known query; Samsung routes replies to RFCOMM only
/// (docs/PROTOCOL.md). Settings shown in the app are therefore the last
/// values sent, kept by `SettingsStore`.
final class BudsController: NSObject, ObservableObject {
    /// One controller for the app and its App Intents (Shortcuts, Siri,
    /// Control Center, Action button), so they share the same link.
    static let shared = BudsController()

    static let dataPathService = CBUUID(string: "A7A473E9-19C6-491B-AEA6-7EA92B8F043A")
    static let dataPathRX = CBUUID(string: "A7A48311-19C6-491B-AEA6-7EA92B8F043A")   // phone → buds
    static let batteryService = CBUUID(string: "180F")
    static let batteryLevel = CBUUID(string: "2A19")
    static let deviceInfo = CBUUID(string: "180A")
    static let modelNumber = CBUUID(string: "2A24")
    static let firmware = CBUUID(string: "2A26")
    static let presentation = CBUUID(string: "2904")
    static let volumeService = CBUUID(string: "1844")
    static let volumeState = CBUUID(string: "2B7D")        // [volume 0…255, mute, change counter]
    static let volumeControlPoint = CBUUID(string: "2B7E") // [opcode, change counter, (volume)]
    /// LE Audio: ASCS, BASS, PACS, CSIS, VCS (diagnostics evidence only).
    static let leAudioServices: Set<CBUUID> = Set(["184E", "184F", "1850", "1846", "1844"].map { CBUUID(string: $0) })

    @Published private(set) var state: LinkState = .searching {
        didSet {
            guard state != oldValue else { return }
            WidgetSync.shared.update { $0.connected = state == .ready }
            syncLiveActivity()
        }
    }
    @Published private(set) var deviceName: String? {
        didSet { if deviceName != oldValue { WidgetSync.shared.update { $0.deviceName = deviceName } } }
    }
    @Published private(set) var model: BudsModel = .unknown
    @Published private(set) var modelNumber: String?
    @Published private(set) var firmware: String?
    @Published private(set) var battery = BatteryLevels() {
        didSet {
            WidgetSync.shared.update {
                $0.left = battery.left; $0.right = battery.right; $0.caseLevel = battery.caseLevel
            }
        }
    }
    @Published private(set) var volume: Int?
    @Published private(set) var muted = false
    @Published private(set) var nearby: [NearbyDevice] = []
    @Published private(set) var log: [LogLine] = []
    @Published private(set) var lastSendOK: Date?
    @Published private(set) var lastError: String?

    var canControl: Bool { state == .ready }
    /// Collect `nearby` only while the device picker is open: every change re-renders all screens.
    var trackNearby = false
    var currentDeviceID: UUID? { peripheral?.identifier }
    var hasKnownDevice: Bool { knownID != nil }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var rx: CBCharacteristic?
    private var volumeControl: CBCharacteristic?
    private var volumeCounter: UInt8 = 0
    private var batteryRoles: [ObjectIdentifier: Int] = [:]  // 0x010D left, 0x010E right, 0x0110 case
    /// Diagnostics label of each Battery Service level characteristic, e.g. `180F#1`.
    private var batteryInstances: [ObjectIdentifier: String] = [:]
    /// Raw Bluetooth LE record exported with the log; never feeds what is displayed.
    private var diagnostics = BLEDiagnostics()
    /// Learns the broadcast token from weak-signal frames when evidence allows (Buds4 Pro broadcaster).
    private var association = TokenAssociation()
    private var lastAssociationNote: String?
    /// Identities already recorded as "possible other earbud" in diagnostics.
    private var candidateIdentitiesNoted: Set<UUID> = []
    private var merge = BatteryMerge()
    private var advUpdated: Date?
    private var lowBattery = LowBatteryWatch()
    /// Re-publishes the battery once readings may have aged past `freshInterval`, so a value
    /// turns "last known" even when the earbuds go silent and no packet triggers a publish.
    private var staleCheck: DispatchWorkItem?
    private var retryTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var token: Data? = UserDefaults.standard.data(forKey: "pinna.adv.token")
    private var knownID: UUID? = UserDefaults.standard.string(forKey: "pinna.peripheral").flatMap(UUID.init)
    /// Every identity that has shown the Samsung data path (the left and right
    /// earbud may each have their own); all of them are waited for at once.
    private var knownIDs: Set<UUID> = Set((UserDefaults.standard.stringArray(forKey: "pinna.peripherals") ?? []).compactMap(UUID.init))
    /// Pending connects to the other known identities.
    private var alternates: [CBPeripheral] = []
    /// When the current connect attempt was (re)issued.
    private var connectIssued: Date?
    /// No special options: CBConnectPeripheralOptionEnableAutoReconnect made
    /// every connect to Galaxy Buds3 Pro fail with "invalid parameters" (1.0.1).
    private let connectOptions: [String: Any] = [:]
    /// After a failed attempt, wait a moment instead of retrying in a tight loop.
    private var retryNotBefore = Date.distantPast
    /// Cancelled on purpose; `didDisconnect` connects it again. Connecting before
    /// that callback lets the late disconnect cancel the new attempt (idea from the Pinna-Buds-FE fork).
    private var restartAfterCancellation: UUID?
    /// Off after *Forget* until earbuds are picked or *Reconnect* is tapped; before, the
    /// app grabbed the buds connected to the iPhone straight back (idea from the Pinna_fe fork).
    private var autoConnect = true
    /// Forgotten and nothing picked yet.
    var waitingForPick: Bool { !autoConnect && knownID == nil && peripheral == nil }

    override init() {
        super.init()
        if let name = UserDefaults.standard.string(forKey: "pinna.name") { deviceName = name }
        if let number = UserDefaults.standard.string(forKey: "pinna.model") {
            modelNumber = number
            model = BudsModel.detect(modelNumber: number, name: deviceName)
        }
        detectModelByName()
        // Restore identifier: iOS keeps our link alive in the background and
        // relaunches the app with it if the system had to terminate the app.
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: "pinna.central"])
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.resume()
        })
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.backgroundScan()
        })
    }

    deinit {
        retryTimer?.invalidate()
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }

    // MARK: - Control

    /// Writes one settings frame to the data path. Returns false if not ready.
    @discardableResult
    func send(_ command: BudsCommand) -> Bool {
        guard let p = peripheral, let rx = rx, state == .ready else {
            lastError = L("Earbuds are not connected")
            return false
        }
        // Only known settings messages; never reset, firmware, debug or status IDs (CommandSafety).
        guard CommandSafety.isAllowed(command) else {
            note(String(format: "Refused to send message 0x%02X (%@): not an allowed settings message", command.id, command.name))
            return false
        }
        let frame = FrameCodec.encode(id: command.id, payload: command.payload, legacy: model.legacyFrame)
        let type: CBCharacteristicWriteType = rx.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(frame, for: rx, type: type)
        note("→ \(command.name) \(BudsFrame.hex(frame))")
        if type == .withoutResponse { lastSendOK = Date() }
        return true
    }

    /// Volume Control Point opcodes (Bluetooth VCS): 0 down, 1 up, 4 set absolute, 5 unmute, 6 mute.
    func stepVolume(up: Bool) { writeVolume([up ? 0x01 : 0x00, volumeCounter]) }
    func setVolume(_ value: Int) { writeVolume([0x04, volumeCounter, UInt8(max(0, min(255, value)))]) }
    func setMuted(_ on: Bool) { writeVolume([on ? 0x06 : 0x05, volumeCounter]) }

    private func writeVolume(_ bytes: [UInt8]) {
        guard let p = peripheral, let c = volumeControl else { return }
        p.writeValue(Data(bytes), for: c, type: .withResponse)
        note("→ volume \(BudsFrame.hex(Data(bytes)))")
    }

    // MARK: - Connection

    func reconnect() {
        autoConnect = true
        if let p = peripheral, p.state != .disconnected, restartAfterCancellation == nil {
            note("Reconnecting (requested)")
            cancelForRestart(p)
            return
        }
        peripheral = nil; rx = nil
        state = .searching
        resume()
    }

    private func cancelForRestart(_ p: CBPeripheral) {
        restartAfterCancellation = p.identifier
        state = .connecting
        connectIssued = Date()
        central.cancelPeripheralConnection(p)
    }

    /// Forget the remembered buds (e.g. when switching to another pair).
    func forget() {
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        cancelAlternates()
        peripheral = nil; rx = nil; token = nil; knownID = nil; knownIDs = []; restartAfterCancellation = nil
        UserDefaults.standard.removeObject(forKey: "pinna.peripherals")
        for key in ["pinna.adv.token", "pinna.peripheral", "pinna.name", "pinna.model"] { UserDefaults.standard.removeObject(forKey: key) }
        deviceName = nil; modelNumber = nil; model = .unknown; firmware = nil; volume = nil
        battery = BatteryLevels(); merge = BatteryMerge(); advUpdated = nil
        association.reset(); lastAssociationNote = nil; candidateIdentitiesNoted = []
        BatteryHistoryStore.shared.clear()  // the history belongs to the forgotten pair
        autoConnect = false
        note("Forgot the earbuds; staying disconnected until earbuds are picked")
        state = .searching
        resume()
    }

    /// Connect to a device the user picked; it becomes the remembered pair.
    func connect(to id: UUID) {
        guard central.state == .poweredOn,
              let p = central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        autoConnect = true
        let name = nearby.first(where: { $0.id == id })?.name ?? p.name
        if id != knownID, !knownIDs.contains(id), deviceName != nil, name != deviceName {
            startNewPair(name: name)
        }
        knownID = id
        UserDefaults.standard.set(id.uuidString, forKey: "pinna.peripheral")
        connect(p)
    }

    /// Another pair was picked: drop the previous pair's broadcast key, identities, battery
    /// and history, so they don't mix with the new earbuds (idea from the Pinna_fe fork).
    private func startNewPair(name: String?) {
        cancelAlternates()
        if let old = peripheral { central.cancelPeripheralConnection(old) }
        peripheral = nil; rx = nil; volumeControl = nil; volume = nil; restartAfterCancellation = nil
        token = nil; knownIDs = []
        for key in ["pinna.peripherals", "pinna.adv.token", "pinna.name", "pinna.model"] { UserDefaults.standard.removeObject(forKey: key) }
        deviceName = name; modelNumber = nil; firmware = nil; model = .unknown
        detectModelByName()
        battery = BatteryLevels(); merge = BatteryMerge(); advUpdated = nil; lowBattery = LowBatteryWatch()
        staleCheck?.cancel(); staleCheck = nil
        association.reset(); lastAssociationNote = nil; candidateIdentitiesNoted = []
        BatteryHistoryStore.shared.clear()
        note("New earbuds picked: \(name ?? "?")")
    }

    /// Refresh the picker list with devices already connected to the iPhone.
    func refreshNearby() {
        guard central.state == .poweredOn else { return }
        startScan()
        for p in central.retrieveConnectedPeripherals(withServices: [Self.dataPathService, Self.batteryService]) {
            upsertNearby(id: p.identifier, name: p.name ?? L("Unnamed"), rssi: 0, connected: true)
        }
    }

    var logText: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        let header = "\(AppInfo.name) \(AppInfo.version) • \(model.name) \(modelNumber ?? "-") fw \(firmware ?? "-") • \(state)"
        return ([header] + log.map { "[\(f.string(from: $0.date))] \($0.text)" }).joined(separator: "\n")
    }

    /// Raw Bluetooth LE diagnostics since launch, as JSON (format `pinna-ble-diagnostics/1`).
    var diagnosticsJSON: String {
        diagnostics.json(context: BLEDiagnostics.Context(
            app: "\(AppInfo.name) \(AppInfo.version)", model: model.name, modelNumber: modelNumber, firmware: firmware,
            learnedTokenHex: token.map { BLEDiagnostics.hex([UInt8]($0)) },
            knownIdentities: knownIDs.map(\.uuidString).sorted(), currentPeripheral: peripheral?.identifier.uuidString))
    }

    /// What *Copy* and *Share* export: the log followed by the diagnostics.
    /// *Report on GitHub* keeps sending only the log (it is public and URL-limited).
    var exportText: String {
        logText + "\n\n--- Bluetooth LE diagnostics (JSON) ---\n" + diagnosticsJSON
    }

    /// `exportText` with identifiers, earbud names and broadcast tokens replaced by
    /// consistent pseudonyms (`DiagnosticsSanitizer`), for public sharing.
    var sanitizedExportText: String {
        let ids = Array(knownIDs) + [knownID, peripheral?.identifier].compactMap { $0 } + alternates.map(\.identifier)
        let sanitizer = DiagnosticsSanitizer(diagnostics: diagnostics, identifiers: ids,
                                             names: [deviceName, peripheral?.name].compactMap { $0 },
                                             tokenHexes: [token.map { BLEDiagnostics.hex([UInt8]($0)) }].compactMap { $0 })
        return "SANITIZED EXPORT — identifiers, earbud names and broadcast tokens are consistent pseudonyms "
            + "(D001…, Earbuds-1, F0 00 00 00 00 01). Other bytes are as received.\n\n" + sanitizer.apply(exportText)
    }

    // MARK: - Internals

    private func note(_ text: String) {
        log.append(LogLine(date: Date(), text: text))
        if log.count > 500 { log.removeFirst(log.count - 500) }
    }

    private func resume() {
        guard central.state == .poweredOn else { return }
        startScan()
        if peripheral == nil { findConnectedBuds() } else { adoptPhoneConnectedEarbuds() }
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            guard let self = self, self.central.state == .poweredOn,
                  UIApplication.shared.applicationState == .active else { return }
            if self.peripheral == nil {
                self.findConnectedBuds()
            } else if self.state != .ready {
                // The remembered earbud may be away while the other one is connected
                // to the iPhone (Buds4 Pro Test 3): offer it as an alternate.
                self.adoptPhoneConnectedEarbuds()
            }
            if let p = self.peripheral, self.restartAfterCancellation == p.identifier, p.state == .disconnected,
                      let issued = self.connectIssued, Date().timeIntervalSince(issued) > 10 {
                // The disconnect callback never came: connect without it.
                self.restartAfterCancellation = nil
                self.connect(p)
            } else if self.peripheral != nil, self.state == .connecting, self.peripheral?.state != .connected,
                      let issued = self.connectIssued, Date().timeIntervalSince(issued) > 150 {
                // After Bluetooth is toggled or the case is reopened a pending
                // connect can go stale; issue a fresh one.
                // Only a rare safety net: a single earbud answers seldom, and
                // cancelling every 30 s kept missing it (log 1.6.0, right bud only).
                self.reissueConnect(reason: "still connecting after 150 s")
            }
            if self.state == .ready { self.refreshBattery() }
        }
        refreshBattery()
        syncLiveActivity()   // a Live Activity can only be started while the app is open
        watchConnectionEvents()
    }

    /// The buds don't reliably notify battery changes (stuck at 59 % while
    /// really 52 %, 1.8.1), so re-read it on open and while the app is active.
    private func refreshBattery() {
        guard let p = peripheral, p.state == .connected else { return }
        for s in p.services ?? [] where s.uuid == Self.batteryService {
            for c in s.characteristics ?? [] where c.uuid == Self.batteryLevel { p.readValue(for: c) }
        }
    }

    /// While the remembered identity does not answer, look at the earbuds iOS has
    /// connected to the phone with the Samsung data path. One with our name is the
    /// other earbud (`EarbudIdentityPolicy`): remember it and wait for it next to the
    /// main attempt. The single control link stays: the first to answer wins.
    private func adoptPhoneConnectedEarbuds() {
        guard central.state == .poweredOn, autoConnect, state != .ready, let current = peripheral else { return }
        for p in central.retrieveConnectedPeripherals(withServices: [Self.dataPathService]) where p.identifier != current.identifier {
            let known = knownIDs.contains(p.identifier) || p.identifier == knownID
            if !known {
                switch EarbudIdentityPolicy.evaluate(name: p.name, ourName: deviceName, isKnown: false, connectable: true,
                                                     evidence: [.connectedToPhoneWithDataPath]) {
                case .adopt(let reason):
                    note("Found the other earbud \(tag(p)) (connected to the iPhone)")
                    diagnostics.record(.otherEarbudFound, peripheral: p.identifier, name: p.name, detail: reason)
                    rememberIdentity(p.identifier)
                case .candidate(let reason):
                    noteCandidate(p, name: p.name, reason: reason, services: [])
                    continue
                case .ignore:
                    noteCandidate(p, name: p.name, reason: "connected to the iPhone with the Samsung data path, but its name is not ours", services: [])
                    continue
                }
            }
            guard !alternates.contains(where: { $0.identifier == p.identifier }) else { continue }
            p.delegate = self
            alternates.append(p)
            central.connect(p, options: connectOptions)
            note("Also waiting for \(tag(p))")
        }
    }

    /// Records a possible other earbud once per identity (diagnostics only).
    private func noteCandidate(_ p: CBPeripheral, name: String?, reason: String, services: [String]) {
        guard candidateIdentitiesNoted.insert(p.identifier).inserted else { return }
        diagnostics.record(.earbudCandidate, peripheral: p.identifier, name: name,
                           detail: reason + (services.isEmpty ? "" : "; services: " + services.sorted().joined(separator: ", ")))
    }

    /// iOS reports when the buds connect to the phone (e.g. audio after the
    /// case is opened); that is the moment to bring up our LE link too.
    private func watchConnectionEvents() {
        let ids = Array(knownIDs.union(knownID.map { [$0] } ?? []))
        guard !ids.isEmpty else { return }
        central.registerForConnectionEvents(options: [.peripheralUUIDs: ids])
    }

    /// Short identity tag for the log, e.g. "Sluchovody [9FD1]".
    private func tag(_ p: CBPeripheral) -> String {
        "\(p.name ?? "?") [\(p.identifier.uuidString.prefix(4))]"
    }

    /// Also wait for every other known identity; whichever answers first wins.
    private func startAlternates(except id: UUID) {
        cancelAlternates()
        for other in knownIDs where other != id {
            guard let p = central.retrievePeripherals(withIdentifiers: [other]).first else { continue }
            p.delegate = self
            alternates.append(p)
            central.connect(p, options: connectOptions)
            note("Also waiting for \(tag(p))")
        }
    }

    private func cancelAlternates() {
        for p in alternates where p.state != .connected { central.cancelPeripheralConnection(p) }
        alternates.removeAll()
    }

    private func rememberIdentity(_ id: UUID) {
        guard !knownIDs.contains(id) else { return }
        knownIDs.insert(id)
        UserDefaults.standard.set(knownIDs.map(\.uuidString), forKey: "pinna.peripherals")
        note("Known earbud identities: \(knownIDs.count)")
        watchConnectionEvents()
    }

    /// Cancel the pending attempt and start a new one on a fresh handle.
    private func reissueConnect(reason: String) {
        guard central.state == .poweredOn, state != .ready, Date() >= retryNotBefore,
              peripheral?.state != .connected, restartAfterCancellation == nil,
              let id = knownID ?? peripheral?.identifier else { return }
        if let issued = connectIssued, Date().timeIntervalSince(issued) < 5 { return }
        note("Reconnecting (\(reason))")
        if let old = peripheral, old.state != .disconnected {
            cancelForRestart(old)
            return
        }
        let fresh = central.retrieveConnectedPeripherals(withServices: [Self.dataPathService, Self.batteryService])
            .first(where: { $0.identifier == id }) ?? central.retrievePeripherals(withIdentifiers: [id]).first
        guard let p = fresh else { return }
        peripheral = p
        p.delegate = self
        state = .connecting
        connectIssued = Date()
        central.connect(p, options: connectOptions)
        startAlternates(except: p.identifier)
    }

    /// In the background iOS only reports advertisements for listed services.
    /// The other earbud announces LE Audio (`184E`) only now and then, so keep
    /// listening for it while we are not connected.
    private func backgroundScan() {
        central.stopScan()
        guard central.state == .poweredOn, state != .ready else { return }
        central.scanForPeripherals(withServices: [CBUUID(string: "184E")], options: nil)
    }

    private func startScan() {
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    /// Only Samsung buds expose the data path service, so any match is a pair
    /// of buds even when the user renamed them.
    private func findConnectedBuds() {
        guard autoConnect else { return }
        let withDataPath = central.retrieveConnectedPeripherals(withServices: [Self.dataPathService])
        let withBattery = central.retrieveConnectedPeripherals(withServices: [Self.batteryService])
            .filter { $0.identifier == knownID || BudsModel.looksLikeBuds($0.name) }
        let candidates = withDataPath + withBattery
        if let p = candidates.first(where: { $0.identifier == knownID }) ?? candidates.first {
            connect(p)
        } else if let id = knownID, let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            connect(p)
        }
    }

    private func connect(_ p: CBPeripheral) {
        guard Date() >= retryNotBefore else { return }
        // A second connect to the same buds would cancel the pending one.
        if let current = peripheral, current.identifier == p.identifier, state == .connecting || state == .ready,
           current.state != .disconnected { return }
        if let old = peripheral, old.identifier != p.identifier {
            central.cancelPeripheralConnection(old)
            restartAfterCancellation = nil
        }
        peripheral = p
        p.delegate = self
        state = .connecting
        connectIssued = Date()
        note("Connecting to \(tag(p))")
        diagnostics.record(.connecting, peripheral: p.identifier, name: p.name)
        central.connect(p, options: connectOptions)
        startAlternates(except: p.identifier)
    }

    private func upsertNearby(id: UUID, name: String, rssi: Int, connected: Bool, audioHint: Bool = false) {
        let likely = BudsModel.looksLikeBuds(name) || id == knownID || connected || audioHint
        if let i = nearby.firstIndex(where: { $0.id == id }) {
            // Scanning reports dozens of packets a second; publishing each one re-rendered
            // every screen and made iOS 16 lag (1.9.0). The picker only needs ~30 s recency.
            let n = nearby[i]
            if Date().timeIntervalSince(n.lastSeen) < 5, n.name == name, n.likelyBuds || !likely,
               n.connectedToPhone || !connected { return }
            nearby[i].name = name
            if rssi != 0 { nearby[i].rssi = rssi }
            nearby[i].lastSeen = Date()
            nearby[i].likelyBuds = nearby[i].likelyBuds || likely
            nearby[i].connectedToPhone = nearby[i].connectedToPhone || connected
        } else {
            nearby.append(NearbyDevice(id: id, name: name, rssi: rssi, lastSeen: Date(), likelyBuds: likely, connectedToPhone: connected))
        }
        nearby.sort { ($0.likelyBuds ? 1 : 0, $0.rssi) > ($1.likelyBuds ? 1 : 0, $1.rssi) }
        if nearby.count > 40 { nearby.removeLast(nearby.count - 40) }
    }

    /// Some earbuds never report a model number (Buds Core, issue #3); the name still tells.
    private func detectModelByName() {
        if model == .unknown { model = BudsModel.detect(modelNumber: nil, name: deviceName) }
    }

    private func scheduleStaleCheck(_ levels: BatteryLevels) {
        staleCheck?.cancel()
        staleCheck = nil
        guard !levels.fresh.isEmpty else { return }
        let item = DispatchWorkItem { [weak self] in self?.publishBattery(aging: true) }
        staleCheck = item
        DispatchQueue.main.asyncAfter(deadline: .now() + BatteryMerge.freshInterval + 1, execute: item)
    }

    /// `aging`: called by the stale check, not by a new reading, so nothing was observed now.
    private func publishBattery(aging: Bool = false) {
        let now = Date()
        let roles = [BatteryMerge.left, BatteryMerge.right, BatteryMerge.caseRole]
        let merged = BatteryLevels(left: merge.value(BatteryMerge.left), right: merge.value(BatteryMerge.right),
                                   caseLevel: merge.value(BatteryMerge.caseRole),
                                   updated: aging ? battery.updated : (merge.hasGATT ? now : advUpdated),
                                   fresh: Set(roles.filter { merge.reading($0, now: now)?.isFresh == true }))
        let changed = (merged.left, merged.right, merged.caseLevel) != (battery.left, battery.right, battery.caseLevel)
        scheduleStaleCheck(merged)
        // Same values and freshness: refresh the "updated" time at most every 30 s, not on every packet.
        if !changed, merged.fresh == battery.fresh, let last = battery.updated, let now = merged.updated, now.timeIntervalSince(last) < 30 { return }
        guard merged != battery else { return }
        let onlyAged = aging && !changed
        battery = merged
        // A value turning "last known" is not a new observation: keep it out of the history.
        if !onlyAged { BatteryHistoryStore.shared.record(merged) }
        guard changed else { return }
        let t = { (v: Int?) in v.map { "\($0)" } ?? "–" }
        note("Battery L \(t(merged.left)) R \(t(merged.right)) case \(t(merged.caseLevel))")
        if UserDefaults.standard.bool(forKey: BatteryAlerts.enabledKey) {
            for (role, side) in [(BatteryMerge.left, L("Left")), (BatteryMerge.right, L("Right"))]
            where lowBattery.shouldAlert(role, merge.value(role)) {
                BatteryAlerts.post(side: side, level: merge.value(role) ?? 0)
                note("Low battery alert: \(side)")
            }
        }
        syncLiveActivity()
    }

    /// Keeps Galaxy Buds frames (verified header or the unverified variant) and
    /// anything our own earbud identities advertise; ignores other devices.
    /// Nothing is kept while no earbuds are chosen.
    private func recordAdvertisement(_ p: CBPeripheral, _ a: [String: Any], rssi: Int, manufacturer: Data?,
                                     verdict: AdvertisementGate.Verdict, hasSelection: Bool) {
        guard hasSelection else { return }
        let budsHeader: Bool
        switch verdict.header {
        case .verified, .buds4ProExperimental, .variant: budsHeader = true
        default: budsHeader = false
        }
        let ours = p.identifier == knownID || p.identifier == peripheral?.identifier || knownIDs.contains(p.identifier)
        guard budsHeader || ours else { return }
        let serviceData = (a[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]) ?? [:]
        let services = (a[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        diagnostics.recordAdvertisement(
            peripheral: p.identifier, name: (a[CBAdvertisementDataLocalNameKey] as? String) ?? p.name, rssi: rssi,
            connectable: (a[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue, manufacturer: manufacturer,
            serviceData: Dictionary(uniqueKeysWithValues: serviceData.map { ($0.key.uuidString, $0.value) }),
            serviceUUIDs: services.map(\.uuidString), verdict: verdict, learnedToken: token)
    }

    private func learnToken(_ t: Data) {
        token = t
        UserDefaults.standard.set(t, forKey: "pinna.adv.token")
        association.reset()
        note("Learned the battery broadcast key")
    }

    /// Feeds a weak-signal frame to `TokenAssociation`; returns a token only when
    /// the evidence singles it out. Notes each new decision (not every packet).
    private func associate(_ t: Data, _ d: AdvertisedBattery, frame: Data?, rssi: Int) -> Data? {
        let frameModel = frame.flatMap(AdvertisementDecoder.modelColorID).map { BudsModel.detect(colorID: $0).id }
        let modelMatches = model != .unknown && frameModel == model.id
        let gatt = TokenAssociation.GATTLevels(caseLevel: merge.value(.gatt, BatteryMerge.caseRole),
                                               left: merge.value(.gatt, BatteryMerge.left),
                                               right: merge.value(.gatt, BatteryMerge.right))
        let decision = association.observe(token: t, rssi: rssi, modelMatches: modelMatches,
                                           caseLevel: d.caseLevel, left: d.a, right: d.b, gatt: gatt)
        let text: String
        var learned: Data?
        switch decision {
        case .learn(let tok, let reason): text = "learn: \(reason)"; learned = tok
        case .wait(let why): text = "wait: \(why.hasPrefix("consistent observations") ? "collecting consistent observations" : why)"
        case .ambiguous(let n): text = "ambiguous: \(n) candidate broadcasts, nothing learned"
        }
        if text != lastAssociationNote {
            lastAssociationNote = text
            diagnostics.record(.association, peripheral: BLEDiagnostics.noPeripheral, name: nil, detail: text)
            if case .ambiguous = decision { note("Battery broadcast: \(text)") }
        }
        return learned
    }

    /// Starts, updates or ends the battery Live Activity to match the current state.
    func syncLiveActivity() {
        LiveBattery.sync(name: deviceName, battery: battery, connected: state == .ready,
                         appActive: UIApplication.shared.applicationState == .active)
    }
}

// MARK: - CBCentralManagerDelegate

extension BudsController: CBCentralManagerDelegate {
    /// Called before `centralManagerDidUpdateState` when iOS relaunches the
    /// app in the background or hands back a link kept while it was closed.
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let list = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
              let p = list.first(where: { $0.identifier == knownID }) ?? list.first else { return }
        peripheral = p
        p.delegate = self
        state = .connecting
        note("Restored link to \(tag(p)) (\(p.state == .connected ? "connected" : "pending"))")
        diagnostics.record(.restored, peripheral: p.identifier, name: p.name, detail: p.state == .connected ? "connected" : "pending")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if state == .bluetoothOff || state == .unauthorized { state = .searching }
            if let p = peripheral, rx == nil {
                // A restored link: services must be discovered again; a restored
                // pending connect is re-issued so it keeps running.
                if p.state == .connected {
                    p.discoverServices([Self.dataPathService, Self.batteryService, Self.deviceInfo, Self.volumeService])
                } else if p.state == .disconnected {
                    central.connect(p, options: connectOptions)
                }
            }
            resume()
        case .unauthorized:
            state = .unauthorized
        default:
            state = .bluetoothOff
            peripheral = nil; rx = nil
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral, advertisementData a: [String: Any], rssi: NSNumber) {
        let manufacturer = a[CBAdvertisementDataManufacturerDataKey] as? Data
        let connectable = (a[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        if connectable, let name = (a[CBAdvertisementDataLocalNameKey] as? String) ?? p.name, !name.isEmpty {
            // Renamed buds still advertise Samsung (0x0075) or Swift Pair (0x0006, 03) data.
            let m = [UInt8](manufacturer ?? Data())
            let hint = m.count >= 3 && ((m[0] == 0x75 && m[1] == 0x00) || (m[0] == 0x06 && m[1] == 0x00 && m[2] == 0x03))
            if trackNearby { upsertNearby(id: p.identifier, name: name, rssi: rssi.intValue, connected: false, audioHint: hint) }
            // In LE Audio each earbud is its own LE device with its own identity
            // but the same name; the other earbud advertises the Samsung data
            // path in its service data (measured: [8E49] next to [9FD1]).
            let serviceData = (a[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]) ?? [:]
            let advertised = (a[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
            var evidence: Set<EarbudIdentityPolicy.Evidence> = []
            if serviceData[Self.dataPathService] != nil { evidence.insert(.dataPathServiceData) }
            if !Set(advertised + Array(serviceData.keys)).isDisjoint(with: Self.leAudioServices) { evidence.insert(.leAudioServices) }
            switch EarbudIdentityPolicy.evaluate(name: name, ourName: deviceName,
                                                 isKnown: knownIDs.contains(p.identifier) || p.identifier == knownID,
                                                 connectable: true, evidence: evidence) {
            case .adopt(let reason):
                note("Found the other earbud \(tag(p))")
                diagnostics.record(.otherEarbudFound, peripheral: p.identifier, name: name,
                                   bytes: serviceData[Self.dataPathService], detail: reason)
                rememberIdentity(p.identifier)
            case .candidate(let reason):
                noteCandidate(p, name: name, reason: reason,
                              services: advertised.map(\.uuidString) + serviceData.keys.map { "data:" + $0.uuidString })
            case .ignore:
                break
            }
            if knownIDs.contains(p.identifier) || p.identifier == knownID {
                if peripheral == nil {
                    connect(p)
                } else if state != .ready, p.identifier != peripheral?.identifier,
                          !alternates.contains(where: { $0.identifier == p.identifier }) {
                    // It is advertising right now: wait for it next to the main attempt.
                    p.delegate = self
                    alternates.append(p)
                    central.connect(p, options: connectOptions)
                    note("Also waiting for \(tag(p))")
                }
            }
        }
        // With no earbuds chosen (after Forget) any Samsung buds nearby would show their battery.
        // The gate takes the same decision as before 1.12.1-custom and names the reason.
        let hasSelection = knownID != nil || peripheral != nil
        var verdict = AdvertisementGate.evaluate(manufacturer: manufacturer, hasSelection: hasSelection,
                                                 learnedToken: token, rssi: rssi.intValue, selectedModelID: model.id)
        recordAdvertisement(p, a, rssi: rssi.intValue, manufacturer: manufacturer, verdict: verdict, hasSelection: hasSelection)
        if verdict.rejection == .weakSignalBeforeTokenLearned, let d = verdict.decoded, let t = d.token,
           let learned = associate(t, d, frame: manufacturer, rssi: rssi.intValue) {
            // Evidence-backed association: decide again with the token as if learned.
            verdict = AdvertisementGate.evaluate(manufacturer: manufacturer, hasSelection: hasSelection,
                                                 learnedToken: learned, rssi: rssi.intValue, selectedModelID: model.id)
            if verdict.accepted != nil { learnToken(learned) }
        }
        guard let decoded = verdict.accepted, let data = manufacturer else { return }
        if let t = verdict.learnToken { learnToken(t) }
        // Raw bytes per role: 0...100 is a level, anything above marks only that role unavailable.
        let raw = decoded.rawValues.map(Int.init)
        let now = Date()
        merge.setRaw(.adv, BatteryMerge.caseRole, raw.count > 0 ? raw[0] : nil, now: now)
        merge.setRaw(.adv, BatteryMerge.left, raw.count > 1 ? raw[1] : nil, now: now)
        merge.setRaw(.adv, BatteryMerge.right, raw.count > 2 ? raw[2] : nil, now: now)
        advUpdated = Date()
        if let id = AdvertisementDecoder.modelColorID(data), model == .unknown {
            model = BudsModel.detect(colorID: id)
        }
        publishBattery()
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        let isAlternate = p.identifier != peripheral?.identifier && alternates.contains { $0.identifier == p.identifier }
        guard p.identifier == peripheral?.identifier || isAlternate else { return }
        if isAlternate {
            // The other earbud answered first: use it and drop the main attempt.
            // Also a link that is up without the data channel, which used to stay open unused.
            if let old = peripheral { central.cancelPeripheralConnection(old) }
            alternates.removeAll { $0.identifier == p.identifier }
        }
        cancelAlternates()
        peripheral = p
        p.delegate = self
        connectIssued = nil
        restartAfterCancellation = nil
        knownID = p.identifier
        watchConnectionEvents()
        UserDefaults.standard.set(p.identifier.uuidString, forKey: "pinna.peripheral")
        if let name = p.name {
            deviceName = name
            UserDefaults.standard.set(name, forKey: "pinna.name")
        }
        detectModelByName()
        note("Connected to \(tag(p))")
        diagnostics.record(.connected, peripheral: p.identifier, name: p.name, detail: isAlternate ? "alternate identity answered first" : nil)
        rx = nil; batteryRoles.removeAll(); batteryInstances.removeAll(); merge.clear(.gatt)
        p.discoverServices([Self.dataPathService, Self.batteryService, Self.deviceInfo, Self.volumeService])
    }

    func centralManager(_ central: CBCentralManager, connectionEventDidOccur event: CBConnectionEvent, for p: CBPeripheral) {
        // iOS also reports our own LE link here, so this must never cancel
        // anything; it only starts a connect when none is pending.
        guard event == .peerConnected, p.identifier == knownID || knownIDs.contains(p.identifier), peripheral == nil else { return }
        note("Earbuds connected to the phone")
        connect(p)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        diagnostics.record(.connectFailed, peripheral: p.identifier, name: p.name, detail: error?.localizedDescription)
        guard p.identifier == peripheral?.identifier else { return }
        note("Connection failed: \(error?.localizedDescription ?? "-")")
        retryNotBefore = Date().addingTimeInterval(3)
        peripheral = nil
        state = .searching
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        diagnostics.record(.disconnected, peripheral: p.identifier, name: p.name,
                           detail: [p.identifier == peripheral?.identifier ? "current link" : "not the current link",
                                    error?.localizedDescription].compactMap { $0 }.joined(separator: ": "))
        guard p.identifier == peripheral?.identifier else { return }
        // A restart we asked for falls through to the reconnect below.
        if restartAfterCancellation == p.identifier { restartAfterCancellation = nil }
        note("Disconnected \(tag(p))\(error.map { ": \($0.localizedDescription)" } ?? "")")
        rx = nil; volumeControl = nil; volume = nil; merge.clear(.gatt)
        publishBattery()
        if central.state == .poweredOn {
            // Reconnect right away; iOS completes it when the buds are back.
            state = .connecting
            connectIssued = Date()
            central.connect(p, options: connectOptions)
            startAlternates(except: p.identifier)
            if UIApplication.shared.applicationState == .background { backgroundScan() }
        } else {
            peripheral = nil
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BudsController: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        let services = p.services ?? []
        diagnostics.record(.services, peripheral: p.identifier, name: p.name,
                           detail: services.map(\.uuid.uuidString).joined(separator: ", ") + (error.map { " (error: \($0.localizedDescription))" } ?? ""))
        if !services.contains(where: { $0.uuid == Self.dataPathService }) {
            state = .noControlPath
            note("No Samsung data channel on this device")
        }
        for s in services { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        for c in s.characteristics ?? [] {
            switch (s.uuid, c.uuid) {
            case (Self.dataPathService, Self.dataPathRX):
                rx = c
                rememberIdentity(p.identifier)
                state = .ready
                note("Control ready")
                if UIApplication.shared.applicationState == .background { central.stopScan() }
            case (Self.batteryService, Self.batteryLevel):
                let n = (p.services ?? []).filter { $0.uuid == Self.batteryService }.firstIndex { $0 === s } ?? -1
                let instance = "180F#\(n)"
                batteryInstances[ObjectIdentifier(c)] = instance
                diagnostics.record(.batteryCharacteristic, peripheral: p.identifier, name: p.name, instance: instance,
                                   detail: "properties 0x" + String(c.properties.rawValue, radix: 16))
                p.discoverDescriptors(for: c)
                p.readValue(for: c)
                p.setNotifyValue(true, for: c)
            case (Self.deviceInfo, Self.modelNumber), (Self.deviceInfo, Self.firmware):
                p.readValue(for: c)
            case (Self.volumeService, Self.volumeState):
                p.readValue(for: c)
                p.setNotifyValue(true, for: c)
            case (Self.volumeService, Self.volumeControlPoint):
                volumeControl = c
            default:
                break
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverDescriptorsFor c: CBCharacteristic, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        for d in c.descriptors ?? [] where d.uuid == Self.presentation { p.readValue(for: d) }
    }

    /// Battery Service instances are labelled by their 2904 description:
    /// 0x010D left, 0x010E right, 0x0110 case.
    func peripheral(_ p: CBPeripheral, didUpdateValueFor d: CBDescriptor, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        if d.uuid == Self.presentation, let c = d.characteristic {
            let raw = d.value as? Data
            let format = raw.flatMap(BLEDiagnostics.presentationFormat)
            diagnostics.record(.presentationFormat, peripheral: p.identifier, name: p.name,
                               instance: batteryInstances[ObjectIdentifier(c)],
                               role: format.map { BLEDiagnostics.roleName($0.description) } ?? "unreadable",
                               bytes: raw,
                               detail: [format.map { String(format: "namespace %02X", $0.namespace) },
                                        error.map { "error: \($0.localizedDescription)" }].compactMap { $0 }.joined(separator: "; "))
        }
        guard d.uuid == Self.presentation, let c = d.characteristic, let data = d.value as? Data, data.count >= 7 else { return }
        let b = [UInt8](data)
        let role = Int(b[5]) | (Int(b[6]) << 8)
        batteryRoles[ObjectIdentifier(c)] = role
        if let v = c.value?.first { merge.setRaw(.gatt, role, Int(v)) }
        publishBattery()
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        if c.uuid == Self.batteryLevel {
            let role = batteryRoles[ObjectIdentifier(c)]
            let roleName = BLEDiagnostics.roleName(role)
            let outcome: String
            if let error { outcome = "error: \(error.localizedDescription)" }
            else if role == nil { outcome = "role not known yet (2904 pending); applied when it arrives" }
            else if roleName.hasPrefix("unmapped") { outcome = "unmapped role: stored but not displayed" }
            else if let v = c.value?.first, v > 100 { outcome = "above 100: unavailable" }
            else { outcome = "applied" }
            diagnostics.record(.batteryValue, peripheral: p.identifier, name: p.name,
                               instance: batteryInstances[ObjectIdentifier(c)], role: roleName, bytes: c.value, detail: outcome)
        }
        guard error == nil, let data = c.value else { return }
        switch c.uuid {
        case Self.batteryLevel:
            if let role = batteryRoles[ObjectIdentifier(c)], let v = data.first {
                merge.setRaw(.gatt, role, Int(v))
                publishBattery()
            }
        case Self.modelNumber:
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .controlCharacters.union(.whitespaces))
            modelNumber = text
            UserDefaults.standard.set(text, forKey: "pinna.model")
            model = BudsModel.detect(modelNumber: text, name: deviceName)
            note("Model \(text) → \(model.name)")
            diagnostics.record(.deviceInfo, peripheral: p.identifier, name: p.name, bytes: data, detail: "model number \(text)")
        case Self.firmware:
            firmware = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .controlCharacters.union(.whitespaces))
            diagnostics.record(.deviceInfo, peripheral: p.identifier, name: p.name, bytes: data, detail: "firmware \(firmware ?? "")")
        case Self.volumeState:
            let b = [UInt8](data)
            if b.count >= 3 { volume = Int(b[0]); muted = b[1] != 0; volumeCounter = b[2] }
        default:
            break
        }
    }

    /// Diagnostics only: whether battery notifications were really enabled.
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p.identifier == peripheral?.identifier, c.uuid == Self.batteryLevel else { return }
        diagnostics.record(.notifyState, peripheral: p.identifier, name: p.name, instance: batteryInstances[ObjectIdentifier(c)],
                           role: BLEDiagnostics.roleName(batteryRoles[ObjectIdentifier(c)]),
                           detail: error.map { "error: \($0.localizedDescription)" } ?? (c.isNotifying ? "notifying" : "not notifying"))
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }   // a dropped attempt or old link
        if c.uuid == Self.volumeControlPoint {
            if let e = error {
                // Usually a stale change counter: re-read the state and let the user retry.
                note("✕ volume: \(e.localizedDescription)")
                if let state = c.service?.characteristics?.first(where: { $0.uuid == Self.volumeState }) { p.readValue(for: state) }
            }
            return
        }
        guard c.uuid == Self.dataPathRX else { return }
        if let e = error {
            lastError = e.localizedDescription
            note("✕ write failed: \(e.localizedDescription)")
        } else {
            lastSendOK = Date()
            lastError = nil
        }
    }
}
