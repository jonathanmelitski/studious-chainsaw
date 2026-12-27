//
//  CrewVisitsSheet.swift
//  USGS
//

import SwiftUI
import Charts
import USGSShared

/// The visits behind the wadeability estimate: when USGS crews came, what the river was doing, and whether they stood in it.
struct CrewVisitsSheet: View {
    /// The flow now.
    let flow: Double
    let measurements: ChannelMeasurements

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                CrewVisitsGraph(flow: flow, measurements: measurements)
                    .listRowSeparator(.hidden)
                visits("When it was near \(cubicFeet(flow))", measurements.visits(nearFlow: flow))
                visits("When they waded", measurements.measurements.filter { $0.waded == true })
            }
            .listStyle(.plain)
            .navigationTitle("USGS visits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func visits(_ title: String, _ visits: [ChannelMeasurements.Measurement]) -> some View {
        if !visits.isEmpty {
            Section(title) {
                ForEach(Array(visits.sorted { $0.date > $1.date }.enumerated()), id: \.offset) { _, visit in
                    CrewVisitRow(visit: visit)
                }
            }
        }
    }
}

private func cubicFeet(_ flow: Double) -> String {
    "\(flow.formatted(.number.precision(.significantDigits(1...3)))) ft\u{00B3}/s"
}

private struct CrewVisitRow: View {
    let visit: ChannelMeasurements.Measurement

    private var method: String? {
        switch visit.method {
        case .wading: "Waded"
        case .bridge: "From a bridge"
        case .cableway: "From a cableway"
        case .boat: "From a boat"
        case .ice: "Through ice"
        case .unknown: nil
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(visit.date.formatted(.dateTime.month(.abbreviated).day().year()))
                    .font(.headline)
                if let method {
                    Text(method)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(visit.depth.formatted(.number.precision(.fractionLength(1)))) ft deep")
                    .font(.headline)
                Text("\(cubicFeet(visit.flow)), \(visit.speed.formatted(.number.precision(.fractionLength(1)))) ft/s")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// Every visit, by how much water there was and how deep it ran. Where the filled dots stop is where crews stop wading.
struct CrewVisitsGraph: View {
    let flow: Double
    let measurements: ChannelMeasurements

    private static let waded = Color(red: 0.16, green: 0.5, blue: 0.6)

    private var flows: ClosedRange<Double> {
        let all = measurements.measurements.map(\.flow) + [flow]
        return (all.min()! * 0.8)...(all.max()! * 1.25)
    }

    /// 100, 300, 1,000 and so on, or only the tens when there are plenty.
    private var marks: [Double] {
        let tens = (-1...6).map { pow(10, Double($0)) }.filter(flows.contains)
        return tens.count >= 3 ? tens : (-1...6).flatMap { [pow(10, Double($0)), 3 * pow(10, Double($0))] }.filter(flows.contains)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                legend("Waded", isWaded: true)
                legend("Didn't wade", isWaded: false)
            }
            Chart {
                ForEach(Array(measurements.measurements.enumerated()), id: \.offset) { _, visit in
                    if let waded = visit.waded {
                        PointMark(x: .value("Flow", visit.flow), y: .value("Depth", visit.depth))
                            .symbol { dot(isWaded: waded) }
                    }
                }
                RuleMark(x: .value("Now", flow))
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("Now \(cubicFeet(flow))")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
            }
            // Rivers range from a trickle to a flood, so each step is a multiple.
            .chartXScale(domain: flows, type: .log)
            .chartXAxis {
                AxisMarks(values: marks) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let depth = value.as(Double.self) {
                            Text("\(depth.formatted()) ft")
                        }
                    }
                }
            }
            .frame(height: 200)
            .padding(.top, 24)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
    }

    private func legend(_ title: String, isWaded: Bool) -> some View {
        HStack(spacing: 6) {
            dot(isWaded: isWaded)
            Text(title)
        }
        .font(.subheadline)
        .accessibilityHidden(true)
    }

    private func dot(isWaded: Bool) -> some View {
        Circle()
            .fill(isWaded ? Self.waded.opacity(0.75) : .clear)
            .stroke(isWaded ? Self.waded : Color.secondary.opacity(0.6), lineWidth: 1.5)
            .frame(width: 8, height: 8)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        CrewVisitsSheet(flow: 1840, measurements: .sample)
    }
}
