//
//  RiverRuler.swift
//  USGS
//

import SwiftUI
import USGSShared

/// Where the river stands against what's normal: green is the normal range, and the marker is the river. As tall as it's given.
struct RiverRuler: View {
    let river: RiverLevel
    let condition: GageCondition

    static let width: CGFloat = 16
    private static let markerHeight: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            ZStack {
                Color(uiColor: .tertiarySystemFill)
                // `RiverLevel` always puts the normal range across the middle half.
                Color.green.opacity(0.45)
                    .frame(height: height / 2)
            }
            .frame(width: Self.width / 2)
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(condition.color)
                    .stroke(Color(uiColor: .systemBackground), lineWidth: 2)
                    .frame(height: Self.markerHeight)
                    // Kept whole at the very top and bottom.
                    .offset(y: (height - Self.markerHeight) * (1 - river.level))
            }
        }
        .frame(width: Self.width)
        .accessibilityHidden(true)
    }
}

#Preview {
    let metric = Location.sampleData.metrics.first(where: { $0.descriptor.code == "00060" })!
    let status = GageStatus(metric: metric, statistics: .sample)
    RiverRuler(river: RiverLevel(status: status)!, condition: status.condition!)
        .frame(height: 40)
        .padding()
}
