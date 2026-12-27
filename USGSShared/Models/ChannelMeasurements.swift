//
//  ChannelMeasurements.swift
//  USGS
//

import Foundation

/// What USGS crews found each time they went to a gage and measured the river by hand.
public struct ChannelMeasurements: Codable, Sendable {
    public struct Measurement: Codable, Sendable {
        public let date: Date
        public let flow: Double
        /// Averaged across the river, in feet.
        public let depth: Double
        /// In feet per second.
        public let speed: Double
        public let method: Method

        /// Whether they stood in the river to do it. Nil when they didn't say, or worked from ice.
        public var waded: Bool? {
            switch method {
            case .wading: true
            case .bridge, .cableway, .boat: false
            case .ice, .unknown: nil
            }
        }
    }

    public enum Method: String, Codable, Sendable {
        case wading, bridge, cableway, boat, ice, unknown
    }

    let fetchedAt: Date
    public let measurements: [Measurement]

    public var isEmpty: Bool { measurements.isEmpty }

    /// What the river is like where crews measure it.
    public struct Conditions: Sendable {
        public let depth: Double
        public let speed: Double
    }

    /// The visits when the flow was most like this. Empty when crews have rarely seen it like this, rather than guessing.
    public func visits(nearFlow flow: Double) -> [Measurement] {
        guard flow > 0 else { return [] }
        let similar = measurements
            .filter { $0.flow >= flow / 1.5 && $0.flow <= flow * 1.5 }
            .sorted { abs($0.flow - flow) < abs($1.flow - flow) }
            .prefix(11)
        return similar.count >= 5 ? Array(similar) : []
    }

    public func conditions(atFlow flow: Double) -> Conditions? {
        let similar = visits(nearFlow: flow)
        guard !similar.isEmpty else { return nil }
        return Conditions(depth: Self.middle(of: similar.map(\.depth)), speed: Self.middle(of: similar.map(\.speed)))
    }

    /// The average depth that nearly all of their wading stays within. The deepest tenth is left out, as it holds mistakes and
    /// rare exceptions. Nil when they've hardly ever waded here.
    ///
    /// How often they wade says less, since crews use a bridge when there is one, even in easy water.
    public var wadingDepth: Double? {
        let waded = measurements.filter { $0.waded == true }.map(\.depth).sorted()
        guard waded.count >= 5 else { return nil }
        return waded[Int(Double(waded.count - 1) * 0.9)]
    }

    private static func middle(of values: [Double]) -> Double {
        let sorted = values.sorted()
        let half = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[half - 1] + sorted[half]) / 2 : sorted[half]
    }

    // MARK: On the phone

    private static let refreshInterval: TimeInterval = 30 * 24 * 60 * 60

    var needsRefresh: Bool {
        abs(Date.now.timeIntervalSince(fetchedAt)) > Self.refreshInterval
    }

    private static func url(for id: String) -> URL {
        URL.cachesDirectory.appending(path: "ChannelMeasurements/\(id).json")
    }

    static func load(id: String) async -> ChannelMeasurements? {
        guard let data = try? Data(contentsOf: url(for: id)) else { return nil }
        return try? JSONDecoder().decode(ChannelMeasurements.self, from: data)
    }

    func save(id: String) async {
        let url = Self.url(for: id)
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// A made-up river that crews wade below about 1,500 ft³/s, for previews.
    public static let sample = ChannelMeasurements(fetchedAt: .now, measurements: (0..<80).map { index in
        let flow = 50 * pow(1.09, Double(index))
        let wobble = 1 + 0.12 * sin(Double(index) * 2.3)
        return Measurement(date: .now.addingTimeInterval(-Double((index * 37) % 80) * 45 * 86400), flow: flow, depth: 0.09 * pow(flow, 0.45) * wobble,
                           speed: 0.05 * pow(flow, 0.45), method: flow < 1500 ? .wading : .bridge)
    })
}

/// The USGS measurements service's reply. Numbers arrive as text.
struct USGSChannelMeasurements: Decodable {
    let features: [Feature]

    struct Feature: Decodable {
        let properties: Properties
    }

    struct Properties: Decodable {
        let time: String
        let channel_flow: String?
        let channel_area: String?
        let channel_width: String?
        let channel_velocity: String?
        let measurement_type: String?
    }
}

extension ChannelMeasurements {
    init(_ reply: USGSChannelMeasurements) {
        func number(_ text: String?) -> Double? {
            text.flatMap(Double.init).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        self.init(fetchedAt: .now, measurements: reply.features.map(\.properties).compactMap { entry in
            guard let flow = number(entry.channel_flow), let area = number(entry.channel_area),
                  let width = number(entry.channel_width), let speed = number(entry.channel_velocity),
                  let date = try? Date(entry.time, strategy: .iso8601) else { return nil }
            // "BridgeDownstreamSide" and "MannedMovingBoat", for example.
            let type = entry.measurement_type ?? ""
            let method: Method = if type == "Wading" { .wading }
                else if type.contains("Bridge") { .bridge }
                else if type.contains("Boat") { .boat }
                else if type == "Cableway" { .cableway }
                else if type == "Ice" { .ice }
                else { .unknown }
            return Measurement(date: date, flow: flow, depth: area / width, speed: speed, method: method)
        })
    }
}
