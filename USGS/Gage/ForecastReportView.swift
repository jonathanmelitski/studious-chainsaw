//
//  ForecastReportView.swift
//  USGS
//

import SwiftUI
import Charts
import USGSShared

extension ForecastOutlook {
    func headline(for kind: MetricKind) -> String {
        let value = kind.formatWithUnit(point.value)
        return switch direction {
        case .peak: "Peaks at \(value)"
        case .rise: "Rises to \(value)"
        case .fall: "Falls to \(value)"
        case .steady: "Holds steady"
        }
    }

    var timing: String {
        let date = point.date.formatted(.dateTime.weekday(.wide).hour())
        return direction == .steady ? "Through \(date)" : date
    }
}

/// What the river does next, and when. The forecast is the surface of the water.
struct ForecastReportView: View {
    let location: Location
    let status: GageStatus
    let outlook: ForecastOutlook

    var measurements: ChannelMeasurements?

    /// Crews measure flow, so this needs a flow forecast even when height leads the page.
    private var days: [ForecastDay]? {
        guard let flow = location.status(forCode: "00060", statistics: nil), let measurements else { return nil }
        let highs = flow.dailyHighs
        let wadingDepth = measurements.wadingDepth
        let days = highs.compactMap { high in
            measurements.conditions(atFlow: high.value).map { ForecastDay(high: high, kind: flow.kind, conditions: $0, wadingDepth: wadingDepth) }
        }
        // A gap in the middle of the week would raise more questions than it answers.
        return days.count == highs.count && days.count > 1 ? days : nil
    }

    var body: some View {
        let latest = status.latest?.date ?? .now
        let points = status.points.filter { $0.date > latest.addingTimeInterval(-24 * 60 * 60) } + status.forecast.filter { $0.date > latest }
        let curve = RiverTimeline(points: points, kind: status.kind)

        ReportPage(tone: .forecast, place: location.displayTitle, surface: curve.surface) {
            VStack(alignment: .leading, spacing: 4) {
                Text(outlook.headline(for: status.kind))
                    .font(.largeTitle.bold())
                Text(outlook.timing)
                    .font(.title2.weight(.semibold))
                    .opacity(0.85)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        } labels: { size in
            picture(of: curve, in: size)
        } sections: {
            if let days {
                DaysAheadSection(days: days)
            } else if !status.dailyHighs.isEmpty {
                DailyHighsSection(status: status)
            }
            if let normal = ForecastAgainstNormal(status: status) {
                AgainstNormalSection(normal: normal, color: ReportTone.forecast.graphColor)
            }
            Text("National Weather Service")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, GageTheme.horizontalPadding)
                .padding(.vertical, 16)
        }
    }

    private struct Marker: Identifiable {
        let date: Date
        let text: String
        let x: Double
        let isMain: Bool

        var id: Date { date }
    }

    /// The headline's point first, then now, then up to three other highs and lows, leaving out any that would overlap.
    private func markers(for timeline: RiverTimeline) -> [Marker] {
        var candidates: [Marker] = []
        if outlook.direction != .steady {
            candidates.append(Marker(date: outlook.point.date, text: status.kind.formatWithUnit(outlook.point.value),
                                     x: timeline.position(of: outlook.point.date), isMain: true))
        }
        if let latest = status.latest, let label = status.latestLabel {
            candidates.append(Marker(date: latest.date, text: label,
                                     x: timeline.position(of: latest.date), isMain: false))
        }
        for turn in status.forecastTurns.prefix(3) {
            candidates.append(Marker(date: turn.date, text: status.kind.formatWithUnit(turn.value),
                                     x: timeline.position(of: turn.date), isMain: false))
        }

        var shown: [Marker] = []
        for marker in candidates where shown.allSatisfy({ abs($0.x - marker.x) > 0.32 }) {
            shown.append(marker)
        }
        return shown
    }

    private func picture(of timeline: RiverTimeline, in size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(markers(for: timeline)) { marker in
                RiverMarker(text: marker.text, x: marker.x, surface: timeline.surface, size: size, isMain: marker.isMain)
            }
            RiverDays(timeline: timeline, size: size)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

@MainActor
private func previewForecast(measurements: ChannelMeasurements? = .sample) -> some View {
    var location = Location.sampleWithForecast
    location.statistics = .sample
    let status = location.statuses.first(where: { $0.outlook != nil })!
    return ForecastReportView(location: location, status: status, outlook: status.outlook!, measurements: measurements)
}

#Preview("Forecast report") {
    previewForecast()
}

#Preview("Without crews") {
    previewForecast(measurements: nil)
}

#Preview("Largest text") {
    previewForecast()
        .dynamicTypeSize(.accessibility5)
}
