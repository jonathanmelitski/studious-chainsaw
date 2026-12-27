//
//  ReportTone.swift
//  USGS
//

import SwiftUI
import USGSShared

enum Report: Hashable, Identifiable {
    case reportCard(gage: String)
    case forecast(gage: String)

    var id: Self { self }
}

/// The color a report's card and page share. Every shade keeps white text at a contrast of 6:1 or better.
enum ReportTone {
    case reportCard(GageCondition)
    case forecast

    var color: Color {
        switch self {
        case .reportCard(.normal): Color(red: 0x1E / 255, green: 0x6B / 255, blue: 0x3A / 255)
        case .reportCard(.below), .reportCard(.above): Color(red: 0x1B / 255, green: 0x4F / 255, blue: 0xA0 / 255)
        case .reportCard(.muchBelow), .reportCard(.muchAbove): Color(red: 0x9F / 255, green: 0x2D / 255, blue: 0x20 / 255)
        // Purple, so it's never mistaken for a condition.
        case .forecast: Color(red: 0x55 / 255, green: 0x30 / 255, blue: 0x8C / 255)
        }
    }

    /// For graphs on the normal page background, where the report's own color is too dark at night.
    var graphColor: Color {
        switch self {
        case .reportCard(let condition): condition.color
        case .forecast: .purple
        }
    }

    /// The top of the page, behind the title bar and status bar.
    var deepColor: Color {
        color.mix(with: .black, by: 0.55)
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [deepColor, color], startPoint: .top, endPoint: .bottom)
    }

    var title: String {
        switch self {
        case .reportCard: "Report Card"
        case .forecast: "Forecast"
        }
    }
}

/// A report's summary on the gage page. It grows into the page it opens, which has the same color.
struct ReportCard: View {
    let report: Report
    let tone: ReportTone
    let headline: String
    let detail: String

    @Environment(AppRouter.self) private var router
    @Environment(\.reportNamespace) private var namespace

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
    }

    var body: some View {
        if let namespace {
            card.matchedTransitionSource(id: report, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        } else {
            card
        }
    }

    private var card: some View {
        Button {
            router.report = report
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(tone.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                }
                .font(.footnote.weight(.semibold))
                .opacity(0.8)

                summary
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tone.gradient, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(headline)
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .opacity(0.85)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A full-screen report. The first screen is the answer over a living picture of the river, and scrolling down shows what's
/// behind it.
struct ReportPage<Statement: View, Labels: View, Sections: View>: View {
    let tone: ReportTone
    let place: String
    let surface: RiverSurface
    @ViewBuilder let statement: Statement
    /// Drawn over the picture, which has the given size.
    @ViewBuilder let labels: (CGSize) -> Labels
    @ViewBuilder let sections: Sections

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsLabels = false
    @State private var isChevronLow = false

    private static var chevronHeight: CGFloat { 72 }

    /// The page is forced dark to keep the status bar white over the color, so the sections ask the phone instead.
    private var sectionScheme: ColorScheme {
        UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            GeometryReader { geometry in
                let bottomInset = geometry.safeAreaInsets.bottom
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            firstScreen(bottomInset: bottomInset) {
                                withAnimation(.smooth(duration: 0.6)) {
                                    proxy.scrollTo("sections", anchor: .top)
                                }
                            }
                            .frame(minHeight: geometry.size.height + bottomInset)

                            VStack(spacing: 0) {
                                Group(subviews: sections) { sections in
                                    ForEach(sections) { section in
                                        if section.id != sections.first?.id {
                                            Divider()
                                                .padding(.horizontal, GageTheme.horizontalPadding)
                                        }
                                        section
                                    }
                                }
                            }
                            .padding(.bottom, 16 + bottomInset)
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(Color.primary)
                            .background(Color(uiColor: .systemBackground))
                            .environment(\.colorScheme, sectionScheme)
                            .id("sections")
                        }
                        .background { StopsAtTop() }
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
        }
        .background(tone.deepColor.ignoresSafeArea())
        // Keeps the status bar white over the color.
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeOut(duration: 0.4).delay(1.3)) {
                showsLabels = true
            }
            guard !reduceMotion else { return }
            // One nudge downward, once there's something to read.
            withAnimation(.easeInOut(duration: 0.4).delay(2)) {
                isChevronLow = true
            } completion: {
                withAnimation(.smooth(duration: 0.6)) {
                    isChevronLow = false
                }
            }
        }
    }

    private func firstScreen(bottomInset: CGFloat, showMore: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            statement
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, GageTheme.horizontalPadding)
                .padding(.top, 16)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                GeometryReader { picture in
                    labels(picture.size)
                }
                .frame(minHeight: 200)

                Button(action: showMore) {
                    Image(systemName: "chevron.compact.down")
                        .font(.system(size: 44, weight: .semibold))
                        .offset(y: isChevronLow ? 8 : 0)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.chevronHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show more")
                .padding(.bottom, bottomInset)
            }
            // The water covers these at first. They appear once it has risen.
            .opacity(showsLabels ? 1 : 0)
            .background {
                RiverScene(surface: surface, tone: tone, floorHeight: Self.chevronHeight + bottomInset)
            }
        }
        .foregroundStyle(.white)
    }

    private var titleBar: some View {
        VStack(spacing: 0) {
            Text(place)
                .font(.headline)
            Text(tone.title)
                .font(.footnote)
                .opacity(0.8)
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, 64)
        .frame(maxWidth: .infinity, minHeight: 56)
        .overlay(alignment: .leading) {
            CloseButton(isOnColor: true) { dismiss() }
                .padding(.leading, 14)
        }
    }
}

/// Turns off the bounce of the scroll view it's in, so pulling down from the top closes the page instead of stretching it.
private struct StopsAtTop: UIViewRepresentable {
    final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) {
                ancestor = view.superview
            }
            (ancestor as? UIScrollView)?.bounces = false
        }
    }

    func makeUIView(context: Context) -> Finder {
        let view = Finder()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Finder, context: Context) {}
}

/// A small labeled value in a report's section.
struct ReportFigure: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CloseButton: View {
    var isOnColor = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isOnColor ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(width: 32, height: 32)
                .background(isOnColor ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(Color(uiColor: .tertiarySystemFill)), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}

/// One fact in a report, with a hairline under it.
struct ReportFact: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent {
                Text(value)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            } label: {
                Text(label)
                    .foregroundStyle(.secondary)
            }
            Divider()
        }
        .accessibilityElement(children: .combine)
    }
}
