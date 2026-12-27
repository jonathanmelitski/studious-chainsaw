//
//  DataSourcesMenu.swift
//  USGS
//

import SwiftUI
import USGSShared

/// Where a gage's numbers come from, each opening the original.
struct DataSourcesMenu: View {
    let location: Location
    var measurements: ChannelMeasurements?

    @Environment(\.openURL) private var openURL

    private struct Source: Identifiable {
        let title: String
        let publisher: String
        let url: String

        var id: String { title }
    }

    private var sources: [Source] {
        let usgs = "U.S. Geological Survey"
        var sources = [Source(title: "Readings", publisher: usgs, url: "https://waterdata.usgs.gov/monitoring-location/USGS-\(location.id)/")]
        if location.forecast != nil {
            sources.append(Source(title: "Forecast", publisher: "National Weather Service", url: "https://water.noaa.gov/gauges/\(location.id)"))
        }
        if location.statistics?.byParameter.isEmpty == false {
            sources.append(Source(title: "Normal ranges", publisher: usgs, url: "https://waterdata.usgs.gov/statistics-documentation/"))
        }
        if measurements?.isEmpty == false {
            let columns = "time,channel_flow,channel_width,channel_area,channel_velocity,measurement_type"
            sources.append(Source(title: "Wadeability", publisher: usgs,
                                  url: "https://api.waterdata.usgs.gov/ogcapi/v0/collections/channel-measurements/items?f=html&limit=100&monitoring_location_id=USGS-\(location.id)&properties=\(columns)"))
        }
        return sources
    }

    var body: some View {
        Menu("Data Sources", systemImage: "book.closed") {
            ForEach(sources) { source in
                Button {
                    if let url = URL(string: source.url) {
                        openURL(url)
                    }
                } label: {
                    Text(source.title)
                    Text(source.publisher)
                }
            }
        }
    }
}

#Preview {
    Menu("More") {
        DataSourcesMenu(location: .sampleWithForecast, measurements: .sample)
    }
}
