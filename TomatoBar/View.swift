import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI
import UniformTypeIdentifiers

extension KeyboardShortcuts.Name {
    static let startStopTimer = Self("startStopTimer")
}

private extension Binding where Value == Int {
    func clamped(to range: ClosedRange<Int>) -> Binding<Int> {
        Binding {
            wrappedValue
        } set: { newValue in
            wrappedValue = Swift.min(Swift.max(newValue, range.lowerBound), range.upperBound)
        }
    }
}

private struct NumericStepperRow: View {
    let title: String
    let suffix: String?
    let range: ClosedRange<Int>
    @Binding var value: Int

    private var formatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = NSNumber(value: range.lowerBound)
        formatter.maximum = NSNumber(value: range.upperBound)
        formatter.numberStyle = .none
        return formatter
    }

    private var validatedValue: Binding<Int> {
        $value.clamped(to: range)
    }

    var body: some View {
        Stepper(value: validatedValue, in: range) {
            HStack {
                Text(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 3) {
                    TextField("", value: validatedValue, formatter: formatter)
                        .multilineTextAlignment(.trailing)
                        .font(.system(.body).monospacedDigit())
                        .frame(width: 32)
                    if let suffix {
                        Text(suffix)
                    }
                }
                .accessibilityLabel(title)
            }
        }
    }
}

private struct IntervalsView: View {
    @EnvironmentObject var timer: TBTimer
    private var minStr = NSLocalizedString("IntervalsView.min", comment: "min")
    private var minSuffix: String {
        String.localizedStringWithFormat(minStr, 0).replacingOccurrences(of: "0", with: "").trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        VStack {
            NumericStepperRow(title: NSLocalizedString("IntervalsView.workIntervalLength.label",
                                                       comment: "Work interval label"),
                              suffix: minSuffix,
                              range: 1 ... 60,
                              value: $timer.workIntervalLength)
            NumericStepperRow(title: NSLocalizedString("IntervalsView.shortRestIntervalLength.label",
                                                       comment: "Short rest interval label"),
                              suffix: minSuffix,
                              range: 0 ... 60,
                              value: $timer.shortRestIntervalLength)
            NumericStepperRow(title: NSLocalizedString("IntervalsView.longRestIntervalLength.label",
                                                       comment: "Long rest interval label"),
                              suffix: minSuffix,
                              range: 1 ... 60,
                              value: $timer.longRestIntervalLength)
            .help(NSLocalizedString("IntervalsView.longRestIntervalLength.help",
                                    comment: "Long rest interval hint"))
            NumericStepperRow(title: NSLocalizedString("IntervalsView.workIntervalsInSet.label",
                                                       comment: "Work intervals per set label"),
                              suffix: nil,
                              range: 1 ... 10,
                              value: $timer.workIntervalsInSet)
            .help(NSLocalizedString("IntervalsView.workIntervalsInSet.help",
                                    comment: "Work intervals in set hint"))
            Spacer().frame(minHeight: 0)
        }
        .padding(4)
    }
}

private struct SettingsView: View {
    @EnvironmentObject var timer: TBTimer

    var body: some View {
        VStack {
            KeyboardShortcuts.Recorder(for: .startStopTimer) {
                Text(NSLocalizedString("SettingsView.shortcut.label",
                                       comment: "Shortcut label"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle(isOn: $timer.stopAfterBreak) {
                Text(NSLocalizedString("SettingsView.stopAfterBreak.label",
                                       comment: "Stop after break label"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch)
            Toggle(isOn: $timer.showTimerInMenuBar) {
                Text(NSLocalizedString("SettingsView.showTimerInMenuBar.label",
                                       comment: "Show timer in menu bar label"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch)
                .onChange(of: timer.showTimerInMenuBar) { _ in
                    timer.updateTimeLeft()
                }
            Toggle(isOn: $timer.showSecondsInMenuBar) {
                Text(NSLocalizedString("SettingsView.showSecondsInMenuBar.label",
                                       comment: "Show seconds in menu bar label"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch)
                .padding(.leading, 16)
                .disabled(!timer.showTimerInMenuBar)
                .onChange(of: timer.showSecondsInMenuBar) { _ in
                    timer.updateTimeLeft()
                }
            Toggle(isOn: $timer.toggleDoNotDisturb) {
                Text(NSLocalizedString("SettingsView.toggleDoNotDisturb.label",
                                       comment: "Toggle Do Not Disturb"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .help(NSLocalizedString("SettingsView.toggleDoNotDisturb.help",
                                    comment: "Toggle Do Not Disturb hint"))
            LaunchAtLogin.Toggle {
                Text(NSLocalizedString("SettingsView.launchAtLogin.label",
                                       comment: "Launch at login label"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch)
            Spacer().frame(minHeight: 0)
        }
        .padding(4)
    }
}

private struct VolumeSlider: View {
    @Binding var volume: Double

    private var level: Int {
        Int((volume * 5).rounded())
    }

    var body: some View {
        /* Shown as 0-10; 5 is the sound's natural loudness */
        HStack(spacing: 4) {
            /* Fixed widths so the track doesn't shift with the icon or between 9 and 10 */
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .foregroundColor(.secondary)
                .frame(width: 20, alignment: .leading)
                .accessibilityHidden(true)
            Text("\(level)")
                .frame(width: 20, alignment: .center)
            Slider(value: $volume, in: 0...2, step: 0.2)
                .labelsHidden()
                .gesture(TapGesture(count: 2).onEnded({
                    volume = 1.0
                }))
        }
    }
}

private struct SoundRow: View {
    @EnvironmentObject var player: TBPlayer
    let sound: TBSound
    let label: String
    @Binding var volume: Double

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.directoryURL = player.customSoundURL(sound)?.deletingLastPathComponent()
            ?? URL(fileURLWithPath: "/System/Library/Sounds")
        if TBStatusItem.shared.runModalKeepingPopover(panel) == .OK, let url = panel.url {
            player.setCustomSound(sound, url: url)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                Spacer()
                Text(player.customSoundNames[sound] ??
                     (sound == .lofi
                         ? NSLocalizedString("SoundsView.noSound.label", comment: "No sound chosen label")
                         : NSLocalizedString("SoundsView.defaultSound.label", comment: "Default sound name")))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundColor(.secondary)
                if player.customSoundNames[sound] != nil {
                    Button {
                        player.resetSound(sound)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .help(NSLocalizedString("SoundsView.resetSound.help", comment: "Use default sound hint"))
                    .accessibilityLabel(NSLocalizedString("SoundsView.resetSound.help",
                                                          comment: "Use default sound hint"))
                }
                Button {
                    chooseFile()
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.borderless)
                .help(NSLocalizedString("SoundsView.chooseSound.help", comment: "Choose sound file hint"))
                .accessibilityLabel(NSLocalizedString("SoundsView.chooseSound.help",
                                                      comment: "Choose sound file hint"))
            }
            VolumeSlider(volume: $volume)
        }
    }
}

private struct SoundsView: View {
    @EnvironmentObject var player: TBPlayer

    var body: some View {
        VStack(spacing: 8) {
            SoundRow(sound: .windup,
                     label: NSLocalizedString("SoundsView.isWindupEnabled.label",
                                              comment: "Windup label"),
                     volume: $player.windupVolume)
            SoundRow(sound: .ding,
                     label: NSLocalizedString("SoundsView.isDingEnabled.label",
                                              comment: "Ding label"),
                     volume: $player.dingVolume)
            HStack {
                Text(NSLocalizedString("SoundsView.workAmbience.label",
                                       comment: "Work ambience label"))
                Spacer()
                Picker("", selection: $player.workAmbience) {
                    Text(NSLocalizedString("SoundsView.isLofiEnabled.label",
                                           comment: "Lo-fi label")).tag("lofi")
                    Text(NSLocalizedString("SoundsView.isTickingEnabled.label",
                                           comment: "Ticking label")).tag("ticking")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 170)
                .onChange(of: player.workAmbience) { _ in
                    player.workAmbienceChanged()
                }
            }
            SoundRow(sound: .lofi,
                     label: NSLocalizedString("SoundsView.isLofiEnabled.label",
                                              comment: "Lo-fi label"),
                     volume: $player.lofiVolume)
            SoundRow(sound: .ticking,
                     label: NSLocalizedString("SoundsView.isTickingEnabled.label",
                                              comment: "Ticking label"),
                     volume: $player.tickingVolume)
        }
        .padding(4)
        .onDisappear {
            player.stopPreview()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSPopover.didCloseNotification)) { _ in
            player.stopPreview()
        }
        Spacer().frame(minHeight: 0)
    }
}

private func tbColor(_ kind: TBIntervalKind) -> Color {
    switch kind {
    case .work: return .accentColor
    case .shortRest: return .blue
    case .longRest: return .orange
    }
}

private func tbKindLabel(_ kind: TBIntervalKind) -> String {
    switch kind {
    case .work:
        return NSLocalizedString("StatsView.work.label", comment: "Work")
    case .shortRest:
        return NSLocalizedString("StatsView.shortRest.label", comment: "Short break")
    case .longRest:
        return NSLocalizedString("StatsView.longRest.label", comment: "Long break")
    }
}

private let tbHMFormatter: DateComponentsFormatter = {
    let f = DateComponentsFormatter()
    f.unitsStyle = .abbreviated
    f.allowedUnits = [.hour, .minute]
    return f
}()

private func tbFormatHM(_ seconds: TimeInterval) -> String {
    if seconds < 60 { return "0m" }
    return tbHMFormatter.string(from: seconds) ?? "0m"
}

private let tbClockFormatter: DateFormatter = {
    let f = DateFormatter()
    f.timeStyle = .short
    f.dateStyle = .none
    return f
}()

private let tbDayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("MMMd")
    return f
}()

/* Anything under a minute is treated as "no data" so a just-started or
 * idle day renders as an empty track instead of a full bar. */
private let tbMinTracked: TimeInterval = 60
private let tbTrackColor = Color.primary.opacity(0.08)
private let tbBarRadius: CGFloat = 3

/* Stacked colored bar over a faint track. The overall fill width is scaled
 * by `scaleMax` (the busiest recent day) so short days look short and the
 * longest day fills the bar - they are never normalised to themselves. */
private struct TBBar: View {
    /* (color, seconds) in draw order. */
    let segments: [(Color, TimeInterval)]
    let scaleMax: TimeInterval

    var body: some View {
        let total = segments.reduce(0) { $0 + $1.1 }
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: tbBarRadius).fill(tbTrackColor)
                if total >= tbMinTracked, scaleMax >= tbMinTracked {
                    let fillW = geo.size.width
                        * CGFloat(min(1, total / scaleMax))
                    HStack(spacing: 0) {
                        ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                            Rectangle().fill(s.0)
                                .frame(width: total > 0
                                       ? fillW * CGFloat(s.1 / total) : 0)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: tbBarRadius))
                }
            }
        }
    }
}

private struct TBRecentRow: View {
    let summary: TBDaySummary
    let scaleMax: TimeInterval
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(tbDayFormatter.string(from: summary.day))
                .font(.caption.monospacedDigit())
                .foregroundColor(isSelected ? .primary : .secondary)
                .frame(width: 46, alignment: .leading)
            TBBar(segments: [(.accentColor, summary.workSeconds)],
                  scaleMax: scaleMax)
                .frame(height: 6)
            Text(tbFormatHM(summary.workSeconds))
                .font(.caption.monospacedDigit())
                .foregroundColor(summary.workSeconds >= tbMinTracked
                                 ? .primary : .secondary)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : .clear)
        )
        .contentShape(Rectangle())
    }
}

/* Simple hand-drawn line chart: one polyline per series over equal x steps.
 * All series share the y scale (the tallest value); values are minutes.
 * Hovering shows a crosshair with the precomputed details of that step. */
private struct TBLineChart: View {
    struct Series {
        let color: Color
        let values: [Double]
    }

    /* Details shown when the pointer is over a step */
    struct Step {
        let title: String
        let lines: [(Color, String)]
    }

    let series: [Series]
    let steps: [Step]

    @State private var hoverIndex: Int?

    var body: some View {
        let maxValue = max(series.flatMap { $0.values }.max() ?? 0, 1)
        GeometryReader { geo in
            let count = series.first?.values.count ?? 0
            let stepX = count > 1 ? geo.size.width / CGFloat(count - 1) : 0
            ZStack(alignment: .top) {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: geo.size.height * 0.5))
                    p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height * 0.5))
                }
                .stroke(tbTrackColor, lineWidth: 0.5)
                ForEach(Array(series.enumerated()), id: \.offset) { _, s in
                    Path { p in
                        let n = s.values.count
                        guard n > 1 else { return }
                        for (i, v) in s.values.enumerated() {
                            let pt = CGPoint(
                                x: stepX * CGFloat(i),
                                y: geo.size.height * CGFloat(1 - min(v / maxValue, 1)))
                            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        }
                    }
                    .stroke(s.color, lineWidth: 1.5)
                }
                if let index = hoverIndex, index < steps.count {
                    Path { p in
                        p.move(to: CGPoint(x: stepX * CGFloat(index), y: 0))
                        p.addLine(to: CGPoint(x: stepX * CGFloat(index),
                                              y: geo.size.height))
                    }
                    .stroke(Color.secondary.opacity(0.5), lineWidth: 0.5)
                    tooltip(steps[index])
                        .fixedSize()
                        .frame(width: geo.size.width,
                               alignment: Alignment(
                                   horizontal: alignmentFor(hoverX: stepX * CGFloat(index),
                                                            width: geo.size.width),
                                   vertical: .top))
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    guard stepX > 0 else { return }
                    hoverIndex = min(max(Int((location.x / stepX).rounded()), 0),
                                     count - 1)
                case .ended:
                    hoverIndex = nil
                }
            }
        }
    }

    private func alignmentFor(hoverX: CGFloat, width: CGFloat) -> HorizontalAlignment {
        hoverX < width * 0.5 ? .leading : .trailing
    }

    private func tooltip(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(step.title)
                .font(.caption2.monospacedDigit()).foregroundColor(.secondary)
            ForEach(Array(step.lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 4) {
                    Circle().fill(line.0).frame(width: 5, height: 5)
                    Text(line.1)
                        .font(.caption2.monospacedDigit())
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.95))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
        )
        .padding(.horizontal, 2)
        .padding(.vertical, 1)
    }
}

/* Small caption row with items spread evenly across the chart width */
private struct TBChartLabels: View {
    let labels: [String]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                Text(label)
                    .font(.caption2).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity,
                           alignment: i == 0 ? .leading
                               : (i == labels.count - 1 ? .trailing : .center))
            }
        }
    }
}

private struct StatsView: View {
    @EnvironmentObject var timer: TBTimer
    @StateObject private var store = TBStatsStore()
    @State private var selectedDate = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("", selection: $selectedDate,
                       in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.field)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

            if store.loadError {
                placeholder("StatsView.error.label")
            } else if store.days.isEmpty {
                placeholder("StatsView.empty.label")
            } else {
                content
            }

            Spacer().frame(minHeight: 0)
        }
        .padding(6)
        .onAppear {
            store.load(workLen: timer.workIntervalLength,
                       shortLen: timer.shortRestIntervalLength,
                       longLen: timer.longRestIntervalLength)
        }
    }

    private func placeholder(_ key: String) -> some View {
        VStack {
            Spacer()
            Text(NSLocalizedString(key, comment: ""))
                .font(.caption).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
            Spacer()
        }
    }

    @ViewBuilder private var content: some View {
        let recent = store.recentDays(7)
        let scaleMax = recent
            .map { $0.workSeconds + $0.shortRestSeconds + $0.longRestSeconds }
            .max() ?? 0
        let workScale = recent.map(\.workSeconds).max() ?? 0
        let summary = store.summary(for: selectedDate)
        let selectedDay = Calendar.current.startOfDay(for: selectedDate)
        let hourly = hourlyBuckets(summary.intervals)
        let week = weekSeries()

        // Selected day summary
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(NSLocalizedString("StatsView.worked.label",
                                       comment: "Worked"))
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
                Text(tbFormatHM(summary.workSeconds))
                    .font(.system(.title3).monospacedDigit())
            }
            TBBar(segments: [(.accentColor, summary.workSeconds),
                             (.blue, summary.shortRestSeconds),
                             (.orange, summary.longRestSeconds)],
                  scaleMax: scaleMax)
                .frame(height: 7)
        }

        // By hour of the selected day: work climbs in red, rest in blue
        VStack(alignment: .leading, spacing: 2) {
            Text(NSLocalizedString("StatsView.byHour.label",
                                  comment: "By hour"))
                .font(.caption).foregroundColor(.secondary)
            TBLineChart(
                series: [
                    TBLineChart.Series(color: tbColor(.work), values: hourly.work),
                    TBLineChart.Series(color: .blue, values: hourly.rest),
                ],
                steps: hourSteps(hourly))
            .frame(height: 64)
            TBChartLabels(labels: ["0", "6", "12", "18", "24"])
        }

        Divider()

        // Week trend with totals
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(NSLocalizedString("StatsView.lastDays.label",
                                       comment: "Last 7 days"))
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
                Text(NSLocalizedString("StatsView.work.label", comment: "Work")
                     + " " + tbFormatHM(week.workTotal)
                     + " · " + NSLocalizedString("StatsView.breaks.label",
                                                 comment: "Breaks")
                     + " " + tbFormatHM(week.restTotal))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
            TBLineChart(
                series: [
                    TBLineChart.Series(color: tbColor(.work), values: week.work),
                    TBLineChart.Series(color: .blue, values: week.rest),
                ],
                steps: weekSteps(week))
            .frame(height: 56)
            TBChartLabels(labels: week.labels)
        }

        Divider()

        Text(NSLocalizedString("StatsView.recent.label",
                               comment: "Recent days"))
            .font(.caption).foregroundColor(.secondary)
        VStack(spacing: 1) {
            ForEach(recent) { day in
                TBRecentRow(summary: day, scaleMax: workScale,
                            isSelected: day.day == selectedDay)
                    .onTapGesture { selectedDate = day.day }
            }
        }

        // Raw log last, newest first
        if !summary.intervals.isEmpty {
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(summary.intervals.reversed()) { iv in
                        intervalRow(iv)
                    }
                }
                .padding(.trailing, 2)
            }
            .frame(maxHeight: 90)
        }
    }

    /* Tooltip details for each hour of the selected day */
    private func hourSteps(_ hourly: (work: [Double], rest: [Double])) -> [TBLineChart.Step] {
        let workLabel = NSLocalizedString("StatsView.work.label", comment: "Work")
        let breaksLabel = NSLocalizedString("StatsView.breaks.label", comment: "Breaks")
        return (0 ..< 24).map { hour in
            let start = String(format: "%02d:00", hour)
            let step = TBLineChart.Step(
                title: start + " – " + String(format: "%02d:00", (hour + 1) % 24),
                lines: [
                    (tbColor(.work), workLabel + " " + tbFormatHM(hourly.work[hour] * 60)),
                    (.blue, breaksLabel + " " + tbFormatHM(hourly.rest[hour] * 60)),
                ])
            return step
        }
    }

    /* Tooltip details for each day of the last seven */
    private func weekSteps(_ week: (work: [Double], rest: [Double],
                                    workTotal: TimeInterval, restTotal: TimeInterval,
                                    labels: [String])) -> [TBLineChart.Step] {
        let workLabel = NSLocalizedString("StatsView.work.label", comment: "Work")
        let breaksLabel = NSLocalizedString("StatsView.breaks.label", comment: "Breaks")
        let ofWeek = NSLocalizedString("StatsView.ofWeek.label", comment: "of week")
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: selectedDate)
        return (0 ..< 7).map { i in
            let day = calendar.date(byAdding: .day, value: -(6 - i), to: today) ?? today
            let dateLabel = tbDayFormatter.string(from: day)
            let share = week.workTotal > 0
                ? " (" + String(Int((week.work[i] * 60 / week.workTotal * 100).rounded()))
                    + "% " + ofWeek + ")"
                : ""
            let step = TBLineChart.Step(
                title: dateLabel,
                lines: [
                    (tbColor(.work),
                     workLabel + " " + tbFormatHM(week.work[i] * 60) + share),
                    (.blue, breaksLabel + " " + tbFormatHM(week.rest[i] * 60)),
                ])
            return step
        }
    }

    /* Minutes per hour of the day for one day's intervals, split at hour seams */
    private func hourlyBuckets(_ intervals: [TBInterval]) -> (work: [Double], rest: [Double]) {
        var work = Array(repeating: 0.0, count: 24)
        var rest = Array(repeating: 0.0, count: 24)
        let calendar = Calendar.current
        for iv in intervals {
            var cursor = iv.start
            while cursor < iv.end {
                let parts = calendar.dateComponents([.minute, .second], from: cursor)
                let intoHour = Double(parts.minute ?? 0) * 60 + Double(parts.second ?? 0)
                let segEnd = min(cursor.addingTimeInterval(3600 - intoHour), iv.end)
                let hour = calendar.component(.hour, from: cursor)
                let minutes = segEnd.timeIntervalSince(cursor) / 60
                if iv.kind == .work {
                    work[hour] += minutes
                } else {
                    rest[hour] += minutes
                }
                cursor = segEnd
            }
        }
        return (work, rest)
    }

    /* Last 7 calendar days oldest to newest, zero-filled for quiet days */
    private func weekSeries() -> (work: [Double], rest: [Double],
                                  workTotal: TimeInterval, restTotal: TimeInterval,
                                  labels: [String]) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: selectedDate)
        var work: [Double] = []
        var rest: [Double] = []
        var workTotal = 0.0
        var restTotal = 0.0
        var labels: [String] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let summary = store.summary(for: day)
            work.append(summary.workSeconds / 60)
            rest.append((summary.shortRestSeconds + summary.longRestSeconds) / 60)
            workTotal += summary.workSeconds
            restTotal += summary.shortRestSeconds + summary.longRestSeconds
            let weekday = calendar.component(.weekday, from: day)
            labels.append(calendar.veryShortWeekdaySymbols[weekday - 1])
        }
        return (work, rest, workTotal, restTotal, labels)
    }

    private func intervalRow(_ iv: TBInterval) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tbColor(iv.kind)).frame(width: 6, height: 6)
            Text(tbClockFormatter.string(from: iv.start)
                 + " – "
                 + (iv.continuesToNextDay ? "00:00"
                    : tbClockFormatter.string(from: iv.end)))
                .font(.caption.monospacedDigit())
                .fixedSize()
            Text(tbKindLabel(iv.kind))
                .font(.caption).foregroundColor(.secondary)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if iv.continuesFromPrevDay {
                Text("↰").font(.caption2).foregroundColor(.secondary)
            }
            if iv.continuesToNextDay {
                Text("↴").font(.caption2).foregroundColor(.secondary)
            }
            if iv.isOpenEnded {
                Text("…").font(.caption2).foregroundColor(.secondary)
            }
            Text(tbFormatHM(iv.duration))
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
    }
}

private enum ChildView {
    case intervals, settings, sounds, stats
}

/* The only view observing TBDisplay */
private struct TimerLabel: View {
    @ObservedObject var display: TBDisplay

    var body: some View {
        Text(display.timeLeftString)
    }
}

struct TBPopoverView: View {
    @ObservedObject var timer = TBTimer()
    @State private var buttonHovered = false
    @State private var activeChildView = ChildView.intervals

    private var startLabel = NSLocalizedString("TBPopoverView.start.label", comment: "Start label")
    private var stopLabel = NSLocalizedString("TBPopoverView.stop.label", comment: "Stop label")
    private var startRestLabel = NSLocalizedString("TBPopoverView.startRest.label", comment: "Start rest label")
    private var startWorkLabel = NSLocalizedString("TBPopoverView.startWork.label", comment: "Start work label")
    private var breakNowLabel = NSLocalizedString("TBPopoverView.breakNow.label", comment: "Break now label")
    private var workNowLabel = NSLocalizedString("TBPopoverView.workNow.label", comment: "Work now label")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                switch timer.phase {
                case .idle, .work, .rest:
                    timer.startStop()
                case .awaitingRest:
                    timer.startRest()
                case .awaitingWork:
                    timer.startWork()
                }
                TBStatusItem.shared.closePopover(nil)
            } label: {
                Group {
                    switch timer.phase {
                    case .idle:
                        Text(startLabel)
                    case .work, .rest:
                        if buttonHovered {
                            Text(stopLabel)
                        } else {
                            TimerLabel(display: timer.display)
                        }
                    case .awaitingRest:
                        Text(startRestLabel)
                    case .awaitingWork:
                        Text(startWorkLabel)
                    }
                }
                /*
                  When appearance is set to "Dark" and accent color is set to "Graphite"
                  "defaultAction" button label's color is set to the same color as the
                  button, making the button look blank. #24
                 */
                .foregroundColor(Color.white)
                .font(.system(.body).monospacedDigit())
                .frame(maxWidth: .infinity)
            }
            .onHover { over in
                buttonHovered = over
            }
            .onChange(of: timer.phase) { _ in
                buttonHovered = false
            }
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)

            secondaryButton

            Picker("", selection: $activeChildView) {
                Text(NSLocalizedString("TBPopoverView.intervals.label",
                                       comment: "Intervals label")).tag(ChildView.intervals)
                Text(NSLocalizedString("TBPopoverView.settings.label",
                                       comment: "Settings label")).tag(ChildView.settings)
                Text(NSLocalizedString("TBPopoverView.sounds.label",
                                       comment: "Sounds label")).tag(ChildView.sounds)
                Text(NSLocalizedString("TBPopoverView.stats.label",
                                       comment: "Stats label")).tag(ChildView.stats)
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .pickerStyle(.segmented)
            /* Four tabs are 304pt wide at regular size on macOS 27 and overflow the popover */
            .controlSize(.small)

            GroupBox {
                if #available(macOS 13.0, *) {
                    childView(activeChildView)
                } else {
                    /*
                     Popover can't resize before macOS 13, so keep every tab in
                     the layout to size it to the tallest, showing only the active one
                     */
                    ZStack(alignment: .top) {
                        ForEach([ChildView.intervals, .settings, .sounds, .stats], id: \.self) { child in
                            childView(child)
                                .opacity(child == activeChildView ? 1 : 0)
                                .allowsHitTesting(child == activeChildView)
                                .accessibilityHidden(child != activeChildView)
                        }
                    }
                }
            }

            Group {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.orderFrontStandardAboutPanel()
                } label: {
                    HStack {
                        Text(NSLocalizedString("TBPopoverView.about.label",
                                               comment: "About label"))
                        Spacer()
                        Text("⌘ A").foregroundColor(Color.gray)
                    }
                    /* Plain buttons only hit-test drawn content; include the Spacer gap */
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("a")
                Button {
                    NSApplication.shared.terminate(self)
                } label: {
                    HStack {
                        Text(NSLocalizedString("TBPopoverView.quit.label",
                                               comment: "Quit label"))
                        Spacer()
                        Text("⌘ Q").foregroundColor(Color.gray)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("q")
            }
        }
        .padding(12)
        .frame(width: popoverWidth)
    }

    @ViewBuilder
    private var secondaryButton: some View {
        switch timer.phase {
        case .work:
            Button {
                timer.takeBreakNow()
                TBStatusItem.shared.closePopover(nil)
            } label: {
                Text(breakNowLabel).frame(maxWidth: .infinity)
            }
        case .rest:
            Button {
                timer.skipRest()
                TBStatusItem.shared.closePopover(nil)
            } label: {
                Text(workNowLabel).frame(maxWidth: .infinity)
            }
        case .awaitingRest, .awaitingWork:
            Button {
                timer.startStop()
                TBStatusItem.shared.closePopover(nil)
            } label: {
                Text(stopLabel).frame(maxWidth: .infinity)
            }
        case .idle:
            EmptyView()
        }
    }

    /* macOS 26 controls are larger; at 240pt rows overflow and labels truncate */
    private var popoverWidth: CGFloat {
        if #available(macOS 26.0, *) {
            return 300
        }
        return 240
    }

    @ViewBuilder
    private func childView(_ child: ChildView) -> some View {
        switch child {
        case .intervals:
            IntervalsView().environmentObject(timer)
        case .settings:
            SettingsView().environmentObject(timer)
        case .sounds:
            SoundsView().environmentObject(timer.player)
        case .stats:
            StatsView().environmentObject(timer)
        }
    }
}
