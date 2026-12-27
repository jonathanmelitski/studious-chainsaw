//
//  ReportSections.swift
//  USGS
//

import SwiftUI
import Charts
import USGSShared

/// One part of a report: what it's about, the answer, then what shows it. Pictures can run edge to edge.
struct ReportSection<Content: View>: View {
    let title: String
    var answer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(answer == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                if let answer {
                    Text(answer)
                        .font(.title.bold())
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, GageTheme.horizontalPadding)

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 32)
    }
}

// MARK: Standing in it

extension ChannelMeasurements.Conditions {
    /// Where the water comes to on the angler in `WaderScene`.
    var depthWords: String {
        if WaderScene.isOverHead(depth) { return "Over your head" }
        return switch depth {
        case ..<0.6: "Ankle deep"
        case ..<1.3: "Shin deep"
        case ..<2.1: "Knee deep"
        case ..<2.9: "Thigh deep"
        case ..<3.7: "Waist deep"
        case ..<4.7: "Chest deep"
        default: "Neck deep"
        }
    }
}

/// Depth and speed are estimates, good to about 15%, so they're never more exact than half a foot.
func roughly(_ value: Double) -> String {
    let rounded = value < 10 ? max(0.5, (value * 2).rounded() / 2) : value.rounded()
    return rounded.formatted(.number.precision(.fractionLength(0...1)))
}

struct WadeabilitySection: View {
    let flow: Double
    let conditions: ChannelMeasurements.Conditions
    let measurements: ChannelMeasurements

    @State private var showsVisits = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ReportSection(title: "Wadeability", answer: conditions.depthWords) {
            WaderScene(depth: conditions.depth, wadingDepth: measurements.wadingDepth, openVisits: { showsVisits = true })
                .frame(height: 240)
            HStack(alignment: .top, spacing: 16) {
                ReportFigure(label: "Estimated average depth", value: "About \(roughly(conditions.depth)) ft")
                ReportFigure(label: "Estimated speed", value: "About \(roughly(conditions.speed)) ft/s")
            }
            .padding(.horizontal, GageTheme.horizontalPadding)
        }
        .sheet(isPresented: $showsVisits) {
            CrewVisitsSheet(flow: flow, measurements: measurements)
                // The report is forced dark.
                .preferredColorScheme(colorScheme)
        }
    }
}

// MARK: The days ahead

struct ForecastDay: Identifiable {
    let high: MetricPoint
    let kind: MetricKind
    let conditions: ChannelMeasurements.Conditions
    let wadingDepth: Double?

    var isWadingLevel: Bool {
        wadingDepth.map { conditions.depth <= $0 } ?? false
    }

    var id: Date { high.date }

    /// "today" or "Sunday", for the middle of a sentence.
    var name: String {
        Calendar.current.isDateInToday(high.date) ? "today" : high.date.formatted(.dateTime.weekday(.wide))
    }

    var shortName: String {
        Calendar.current.isDateInToday(high.date) ? "Today" : high.date.formatted(.dateTime.weekday(.abbreviated))
    }
}

/// The same angler every day, so the water is the only thing that changes.
struct DaysAheadSection: View {
    let days: [ForecastDay]

    private var answer: String {
        let wading = days.map(\.isWadingLevel)
        guard let first = wading.firstIndex(of: true) else {
            let deepest = days.max { $0.conditions.depth < $1.conditions.depth }!
            return "\(deepest.conditions.depthWords) \(deepest.name)"
        }
        if let end = wading[first...].firstIndex(of: false) {
            return first == 0 ? "Wading level until \(days[end].name)" : "Wading level \(days[first].name)"
        }
        return first == 0 ? "Wading level through \(days[days.count - 1].name)" : "Wading level by \(days[first].name)"
    }

    var body: some View {
        let ceiling = days.map { WaderScene.ceiling(for: $0.conditions.depth, showsRod: false) }.max() ?? 6.5
        ReportSection(title: "Days ahead", answer: answer) {
            HStack(alignment: .top, spacing: 6) {
                ForEach(days) { day in
                    VStack(spacing: 8) {
                        WaderScene(depth: day.conditions.depth, wadingDepth: day.wadingDepth, ceiling: ceiling, showsRod: false)
                            .frame(height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(spacing: 2) {
                            Text(day.shortName)
                                .font(.subheadline.weight(.semibold))
                            Text("~\(roughly(day.conditions.depth)) ft")
                                .font(.subheadline)
                            Text(day.kind.format(day.high.value))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.shortName)
                    .accessibilityValue([day.conditions.depthWords, "about \(roughly(day.conditions.depth)) feet",
                                         day.kind.formatWithUnit(day.high.value), day.isWadingLevel ? "wading level" : nil]
                        .compactMap { $0 }.joined(separator: ", "))
                }
            }
            // Five columns have no room for the largest sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.horizontal, GageTheme.horizontalPadding)
        }
    }
}

struct DailyHighsSection: View {
    let status: GageStatus

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ReportSection(title: status.kind.unit.isEmpty ? "Daily highs" : "Daily highs, \(status.kind.unit)") {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                ForEach(status.dailyHighs) { day in
                    ReportFigure(label: day.date.formatted(.dateTime.weekday(.abbreviated)), value: status.kind.format(day.value))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, GageTheme.horizontalPadding)
        }
    }
}

// MARK: Against normal

struct ForecastAgainstNormal {
    struct Day: Identifiable {
        let date: Date
        let range: ClosedRange<Double>
        var id: Date { date }
    }

    let points: [MetricPoint]
    let normal: [Day]
    let answer: String

    init?(status: GageStatus) {
        guard let latest = status.latest else { return nil }
        let points = [latest] + status.forecast.filter { $0.date > latest.date }
        let normal = points.compactMap { point in status.normalRange(on: point.date).map { Day(date: point.date, range: $0) } }
        guard points.count > 1, normal.count == points.count, let last = points.last else { return nil }
        self.points = points
        self.normal = normal

        func side(_ index: Int) -> Int {
            points[index].value > normal[index].range.upperBound ? 1 : points[index].value < normal[index].range.lowerBound ? -1 : 0
        }
        func name(_ date: Date) -> String {
            Calendar.current.isDateInToday(date) ? "today" : date.formatted(.dateTime.weekday(.wide))
        }
        let words = [1: "Above normal", -1: "Below normal", 0: "Normal"]
        let now = side(0)
        if let change = points.indices.first(where: { side($0) != now }) {
            let next = side(change)
            answer = next == 0 ? "Back to normal \(name(points[change].date))" : "\(words[next]!) by \(name(points[change].date))"
        } else {
            answer = "\(words[now]!) through \(name(last.date))"
        }
    }
}

struct AgainstNormalSection: View {
    let normal: ForecastAgainstNormal
    let color: Color

    private var scale: ClosedRange<Double> {
        let values = normal.points.map(\.value) + normal.normal.flatMap { [$0.range.lowerBound, $0.range.upperBound] }
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let room = max((high - low) * 0.08, .ulpOfOne)
        return (low - room)...(high + room)
    }

    /// Where the forecast is farthest from the middle of normal, so the band's name has the most room.
    private var labelDay: ForecastAgainstNormal.Day? {
        let inner = zip(normal.points, normal.normal).dropFirst().dropLast()
        return inner.max { Self.gap($0) < Self.gap($1) }?.1
    }

    private static func gap(_ pair: (MetricPoint, ForecastAgainstNormal.Day)) -> Double {
        abs(pair.0.value - (pair.1.range.lowerBound + pair.1.range.upperBound) / 2)
    }

    var body: some View {
        ReportSection(title: "Against normal", answer: normal.answer) {
            Chart {
                ForEach(normal.normal) { day in
                    AreaMark(x: .value("Time", day.date), yStart: .value("Low", day.range.lowerBound), yEnd: .value("High", day.range.upperBound))
                        .foregroundStyle(Color.primary.opacity(0.12))
                }
                ForEach(normal.points) { point in
                    LineMark(x: .value("Time", point.date), y: .value("Forecast", point.value))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                .interpolationMethod(.monotone)

                if let middle = labelDay {
                    PointMark(x: .value("Time", middle.date), y: .value("Normal", (middle.range.lowerBound + middle.range.upperBound) / 2))
                        .symbolSize(0)
                        .annotation(position: .overlay, overflowResolution: .init(x: .fit(to: .plot), y: .disabled)) {
                            Text("Normal")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .chartYScale(domain: scale)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3))
            }
            .frame(height: 200)
            .padding(.horizontal, GageTheme.horizontalPadding)
        }
    }
}
