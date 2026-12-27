//
//  RiverReportCardView.swift
//  USGS
//

import SwiftUI
import Charts
import USGSShared

/// The state of the whole river. The most important reading tells the story over its past week. Below that is what it's like to
/// stand in, and every other reading.
struct RiverReportCardView: View {
    let location: Location
    let lead: GageStatus
    let comparison: GageStatus.Comparison
    var measurements: ChannelMeasurements?

    /// Crews measure flow, whichever reading leads the report.
    private var wadeability: WadeabilitySection? {
        guard let measurements, let flow = location.status(forCode: "00060", statistics: nil), !flow.isStale, let latest = flow.latest,
              let conditions = measurements.conditions(atFlow: latest.value) else { return nil }
        return WadeabilitySection(flow: latest.value, conditions: conditions, measurements: measurements)
    }

    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 72

    var body: some View {
        let timeline = Self.timeline(for: lead)
        let tone = ReportTone.reportCard(lead.condition ?? .normal)

        ReportPage(tone: tone, place: location.displayTitle, surface: timeline.surface) {
            VStack(alignment: .leading, spacing: 0) {
                Text(comparison.amount)
                    .font(.system(size: amountSize, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let phrase = comparison.phrase {
                    Text(phrase)
                        .font(.title2.bold())
                }
                Text(comparison.date)
                    .font(.title3)
                    .opacity(0.85)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(lead.conditionLabel ?? "")
        } labels: { size in
            evidence(on: timeline, in: size)
        } sections: {
            wadeability
            ReportSection(title: "Readings") {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(location.statuses, id: \.kind.code) { status in
                        ReportReading(status: status)
                    }
                }
                .padding(.horizontal, GageTheme.horizontalPadding)
            }
        }
    }

    private static func timeline(for status: GageStatus) -> RiverTimeline {
        let dates = [status.points.first?.date, status.latest?.date].compactMap { $0 }
        let normal = dates.flatMap { date -> [Double] in
            guard let range = status.normalRange(on: date) else { return [] }
            return [range.lowerBound, range.upperBound]
        }
        return RiverTimeline(points: status.points, alongside: normal, kind: status.kind)
    }

    private struct NormalPoint {
        let x: CGFloat
        let low: CGFloat
        let typical: CGFloat
        let high: CGFloat
    }

    private func evidence(on timeline: RiverTimeline, in size: CGSize) -> some View {
        var normal: [NormalPoint] = []
        for step in 0...7 {
            let position = Double(step) / 7
            let date = timeline.date(at: position)
            guard let range = lead.normalRange(on: date), let typical = lead.typical(on: date) else { continue }
            normal.append(NormalPoint(x: size.width * CGFloat(position),
                                      low: RiverSurface.y(ofLevel: timeline.level(of: range.lowerBound), in: size.height),
                                      typical: RiverSurface.y(ofLevel: timeline.level(of: typical), in: size.height),
                                      high: RiverSurface.y(ofLevel: timeline.level(of: range.upperBound), in: size.height)))
        }

        return ZStack(alignment: .topLeading) {
            Path { path in
                guard normal.count > 1 else { return }
                path.addLines(normal.map { CGPoint(x: $0.x, y: $0.high) })
                for point in normal.reversed() {
                    path.addLine(to: CGPoint(x: point.x, y: point.low))
                }
                path.closeSubpath()
            }
            .fill(.white.opacity(0.22))

            if let first = normal.first, let latest = lead.latest, let range = lead.normalRange(on: latest.date) {
                Text("Normal \(lead.kind.format(range.lowerBound))\u{2013}\(lead.kind.formatWithUnit(range.upperBound))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .padding(.leading, GageTheme.horizontalPadding)
                    .padding(.bottom, 6)
                    // Above the band when it's thin, inside it when it isn't.
                    .frame(height: max(24, first.typical - first.high < 28 ? first.high : first.typical), alignment: .bottom)
            }
            if let label = lead.latestLabel {
                RiverMarker(text: label, x: 1, surface: timeline.surface, size: size, isMain: true)
            }
            RiverDays(timeline: timeline, size: size)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// One reading's line in the report: where it stands, what it is, and how that compares.
private struct ReportReading: View {
    let status: GageStatus

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(status.kind.displayName)
                    .font(.headline)
                if let detail = status.comparison?.headline ?? status.trend?.label {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let latest = status.latest {
                Text(status.kind.formatWithUnit(latest.value))
                    .font(.headline)
                    .monospacedDigit()
            }
        }
        .padding(.leading, RiverRuler.width + 10)
        .overlay(alignment: .leading) {
            if let river = RiverLevel(status: status), let condition = status.condition {
                RiverRuler(river: river, condition: condition)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(status.conditionLabel ?? "")
    }
}

@MainActor
private func previewReport(typical: Double? = nil, measurements: ChannelMeasurements? = .sample) -> some View {
    var location = Location.sampleData
    if let typical {
        let percentiles = DailyPercentiles.preview(typical: typical)
        let days = Dictionary(uniqueKeysWithValues: (1...12).flatMap { month in
            (1...31).map { (MonthDay(month: month, day: $0), percentiles) }
        })
        location.statistics = DailyStatistics(byParameter: ["00060": days])
    } else {
        location.statistics = .sample
    }
    let lead = location.statuses.first(where: { $0.comparison != nil })!
    return RiverReportCardView(location: location, lead: lead, comparison: lead.comparison!, measurements: measurements)
}

#Preview("Sample") {
    previewReport()
}

#Preview("High") {
    previewReport(typical: 100)
}

#Preview("Low") {
    previewReport(typical: 50_000)
}

#Preview("Without crews") {
    previewReport(measurements: nil)
}

#Preview("Largest text") {
    previewReport(typical: 100)
        .dynamicTypeSize(.accessibility5)
}
