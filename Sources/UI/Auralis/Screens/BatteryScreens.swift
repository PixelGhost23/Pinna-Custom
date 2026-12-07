import Charts
import SwiftUI
import UserNotifications

// Battery tab: reported readings (BatteryMerge, 120 s freshness), history and the existing
// estimates (BatteryStats). No health, cycle count, capacity or live charging state: the
// earbuds don't report them to an iPhone.

struct BatteryScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter

    var body: some View {
        List {
            Section {
                HardwarePlate(left: model.cell(.left), right: model.cell(.right), caseCell: model.cell(.caseLevel),
                              finish: model.finish, footer: model.batteryFooter, stale: model.batteryStale)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                EstimateRows()
            }
            .auralisRow()

            Section {
                BatteryChartView(samples: model.history.samples, days: 1, compact: true)
                    .frame(height: 130)
                    .padding(.vertical, 6)
            } header: {
                SectionHeader(title: L("Last 24 hours"), actionTitle: L("History")) { router.push(.batteryHistory) }.textCase(nil)
            }
            .auralisRow()

            Section {
                BatteryAlertToggles()
                NavigationLink(value: Route.notifications) { Text(L("Notification settings")) }
            } header: {
                Text(L("Alerts"))
            } footer: {
                Text(L("Battery comes from the earbuds' own broadcasts. The case reports only while it's open nearby. Charging status isn't available on iPhone."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Battery"))
    }
}

/// Listening time left and drain, from the existing BatteryStats estimates.
private struct EstimateRows: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let live = model.buds.state == .ready
        LabeledContent {
            Text(live ? (model.history.timeLeft.map(DurationText.estimate) ?? "—") : "—")
                .font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(AuralisColor.label)
        } label: {
            RowText(title: L("Listening time left"),
                    subtitle: live ? L("For the lower earbud, based on recent use") : L("Shown while the earbuds are connected"))
        }
        if let full = model.history.fullCharge {
            LabeledContent {
                Text("≈ " + DurationText.estimate(full)).monospacedDigit().foregroundStyle(AuralisColor.label)
            } label: {
                RowText(title: L("Full charge lasts"), subtitle: L("At your usual drain"))
            }
        }
    }
}

/// Low battery alert and Live Activity switches (existing keys and behaviour).
struct BatteryAlertToggles: View {
    @EnvironmentObject private var model: AuralisModel
    @AppStorage(LiveBattery.enabledKey) private var liveActivity = false
    @AppStorage(BatteryAlerts.enabledKey) private var lowBatteryAlert = false

    var body: some View {
        ToggleRow(title: L("Low battery alert"), subtitle: L("When either earbud reaches 15%. Once per charge."), isOn: lowBatteryAlert) { on in
            lowBatteryAlert = on
            if on { Task { lowBatteryAlert = await BatteryAlerts.requestPermission() } }
        }
        ToggleRow(title: L("Live Activity"), subtitle: L("Battery on the Lock Screen and in the Dynamic Island while connected"),
                  isOn: liveActivity) { on in
            liveActivity = on
            model.buds.syncLiveActivity()
        }
    }
}

// MARK: - Chart

private struct ChartPoint: Identifiable {
    let part: BatteryPart
    let run: Int
    let time: Date
    let level: Int
    var id: String { "\(part.rawValue)\(time.timeIntervalSince1970)" }
    /// Each unbroken stretch is its own line, so time away leaves a gap.
    var series: String { "\(part.rawValue)\(run)" }
    var title: String { BatteryCellState(part: part, value: nil, fresh: []).title }
    /// The case is drawn thinner and dashed, so the lines differ without colour too.
    var style: StrokeStyle {
        part == .caseLevel ? StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 3]) : StrokeStyle(lineWidth: 2.5, lineCap: .round)
    }
}

struct BatteryChartView: View {
    let samples: [BatterySample]
    let days: Int
    var compact = false

    private static let parts: [BatteryPart] = [.left, .right, .caseLevel]
    private static let colors: [Color] = [AuralisColor.accent, AuralisColor.label, AuralisColor.tertiaryLabel]

    var body: some View {
        let now = Date()
        let from = now.addingTimeInterval(-Double(days) * 86400)
        let points = Self.parts.flatMap { part in
            BatteryStats.chartPoints(samples, part, from: from, to: now, maxPoints: 240)
                .map { ChartPoint(part: part, run: $0.run, time: $0.time, level: $0.level) }
        }
        let titles = Self.parts.map { BatteryCellState(part: $0, value: nil, fresh: []).title }
        if points.count < 2 {
            VStack(spacing: 6) {
                Text(L("No history yet")).font(.headline).foregroundStyle(AuralisColor.label)
                Text(L("Auralis records battery while your earbuds are connected. Check back after you've listened for a while."))
                    .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let dateStyle: Date.FormatStyle.DateStyle = days == 1 ? .omitted : .abbreviated
            Chart {
                RuleMark(y: .value(L("Battery"), BatteryCellState.lowThreshold))
                    .foregroundStyle(AuralisColor.experimental.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                ForEach(points) { p in
                    LineMark(x: .value("Time", p.time), y: .value(L("Battery"), p.level), series: .value("Run", p.series))
                        .foregroundStyle(by: .value("Part", p.title))
                        .lineStyle(p.style)
                        .interpolationMethod(.stepEnd)
                        .accessibilityLabel(p.title + ", " + p.time.formatted(date: dateStyle, time: .shortened))
                        .accessibilityValue("\(p.level) %")
                }
            }
            .chartForegroundStyleScale(domain: titles, range: Self.colors)
            .chartXScale(domain: from...now)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 50, 100]) { value in
                    AxisGridLine().foregroundStyle(AuralisColor.separator)
                    AxisValueLabel { if let v = value.as(Int.self) { Text("\(v)%") } }
                }
            }
            .chartXAxis {
                if compact {
                    AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()) }
                } else {
                    AxisMarks(values: .stride(by: days == 1 ? .hour : .day, count: days == 1 ? 6 : 1)) { _ in
                        AxisGridLine().foregroundStyle(AuralisColor.separator)
                        AxisValueLabel(format: days == 1 ? .dateTime.hour() : .dateTime.weekday(.abbreviated))
                    }
                }
            }
            .chartLegend(compact ? .hidden : .visible)
        }
    }
}

// MARK: - Battery history

struct BatteryHistoryScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var days = 1
    @State private var confirmClear = false

    var body: some View {
        let live = model.buds.state == .ready
        List {
            Section {
                Picker(L("Range"), selection: $days) {
                    Text(L("24 hours")).tag(1)
                    Text(L("7 days")).tag(7)
                }
                .pickerStyle(.segmented)
                BatteryChartView(samples: model.history.samples, days: days)
                    .frame(height: 230)
                    .padding(.vertical, 6)
            }
            .auralisRow()

            Section {
                estimateRow(.left, model.history.left, live: live)
                estimateRow(.right, model.history.right, live: live)
                if let full = model.history.fullCharge {
                    LabeledContent(L("Full charge lasts"), value: "≈ " + DurationText.estimate(full))
                }
            } header: {
                Text(L("Estimates"))
            } footer: {
                Text(L("Estimates follow how fast your earbuds drained recently, so they adapt to how you use them – for example with noise cancelling on. Auralis keeps 14 days of readings on this iPhone."))
            }
            .auralisRow()

            Section {
                Button(L("Clear history"), role: .destructive) { confirmClear = true }
                    .disabled(model.history.samples.isEmpty)
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Battery history"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L("Clear battery history?"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(L("Clear"), role: .destructive) { model.history.clear() }
        }
    }

    private func estimateRow(_ part: BatteryPart, _ e: BatteryEstimate?, live: Bool) -> some View {
        let title = BatteryCellState(part: part, value: nil, fresh: []).title
        let value: String
        if let e {
            if e.charging { value = L("Level rising") }
            else if live, let t = e.remaining { value = L("≈ %@ left", DurationText.estimate(t)) }
            else { value = "\(e.level) %" }
        } else {
            value = "—"
        }
        let subtitle = e?.drainPerHour.map { L("Uses ≈ %ld %% per hour", Int($0.rounded())) } ?? L("Not enough data yet")
        return LabeledContent {
            Text(value).monospacedDigit().foregroundStyle(AuralisColor.label)
        } label: {
            RowText(title: title, subtitle: subtitle)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Notifications

struct NotificationsScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var status: UNAuthorizationStatus?

    var body: some View {
        List {
            Section {
                LabeledContent(L("Notifications"), value: statusText)
                if status == .denied {
                    Button(L("Open Settings")) { model.openSystemSettings() }
                }
            } footer: {
                Text(L("Allowed in iOS Settings"))
            }
            .auralisRow()

            Section(L("Alerts")) {
                BatteryAlertToggles()
            }
            .auralisRow()

            Section {
            } footer: {
                Text(L("The Live Activity updates while Auralis receives battery broadcasts and ends when the earbuds disconnect. All notifications are created on this iPhone. Auralis has no server and sends nothing off your phone."))
            }
        }
        .auralisList()
        .navigationTitle(L("Notifications"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
    }

    private var statusText: String {
        switch status {
        case .authorized, .provisional, .ephemeral: return L("Allowed")
        case .denied: return L("Not allowed")
        case .notDetermined: return L("Not asked yet")
        default: return "—"
        }
    }

    private func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        await MainActor.run { status = settings.authorizationStatus }
    }
}
