//
//  WaderScene.swift
//  USGS
//

import SwiftUI

/// An angler standing in the river, to scale. Everything is measured in feet up from the riverbed, so where the water
/// crosses the body is the real depth.
struct WaderScene: View {
    /// An average adult, to the top of the cap.
    static let personHeight = 5.75

    let depth: Double
    /// How deep crews wade here, drawn as a line to compare the water with.
    var wadingDepth: Double?
    /// The height of the whole picture in feet. Give scenes shown side by side the same one, so they can be compared.
    var ceiling: Double?
    /// The rod needs room to the right of the angler.
    var showsRod = true
    /// Tapping the name of the crews' line.
    var openVisits: (() -> Void)?

    @State private var rise = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var isStill: Bool {
        reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Too deep to stand, so they float.
    nonisolated static func isOverHead(_ depth: Double) -> Bool {
        depth >= 5.3
    }

    /// Room above the angler, and for the rod if they have one.
    static func ceiling(for depth: Double, showsRod: Bool = true) -> Double {
        let floating = isOverHead(depth) ? depth + (showsRod ? 4 : 2.1) : 0
        return max(showsRod ? 8 : 6.5, floating)
    }

    var body: some View {
        let ceiling = ceiling ?? Self.ceiling(for: depth, showsRod: showsRod)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill || scenePhase != .active)) { timeline in
            WaderDrawing(depth: depth * rise, floats: Self.isOverHead(depth),
                         ceiling: ceiling, showsRod: showsRod, wadingDepth: wadingDepth,
                         time: isStill ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
        }
        .accessibilityHidden(true)
        .overlay {
            // Scenes shown side by side are too narrow for its name.
            if let wadingDepth, showsRod {
                WadingLabel(depth: wadingDepth, ceiling: ceiling, action: openVisits)
                    .opacity(rise)
            }
        }
        // The water comes up around them the first time they're seen.
        .onScrollVisibilityChange(threshold: 0.5) { isVisible in
            guard isVisible, rise == 0 else { return }
            withAnimation(isStill ? nil : .easeOut(duration: 1.2)) {
                rise = 1
            }
        }
    }
}

/// Names the line that shows how deep crews wade.
struct WadingLabel: View {
    let depth: Double
    let ceiling: Double
    var action: (() -> Void)?

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let y = height - (depth + WaderDrawing.bed) * height / (ceiling + WaderDrawing.bed)
            Button {
                action?()
            } label: {
                HStack(spacing: 4) {
                    Text("USGS usually wades to ~\(roughly(depth)) ft")
                    if action != nil {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                    }
                }
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(.background)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.primary, in: Capsule())
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(action != nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 12)
                .position(x: geometry.size.width / 2, y: min(y, height - 14))
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// One frame of the scene.
struct WaderDrawing: View, Animatable {
    var depth: Double
    /// Lifted by the water in a life ring once it reaches their chest, instead of standing.
    let floats: Bool
    /// Slate, like a real river. A report's color would put them in red water on an extreme day.
    private let tint = Color(red: 0.2, green: 0.4, blue: 0.47)
    let ceiling: Double
    let showsRod: Bool
    var wadingDepth: Double?
    let time: Double

    /// The riverbed's thickness, in feet.
    static let bed = 0.35

    var animatableData: Double {
        get { depth }
        set { depth = newValue }
    }

    var body: some View {
        Canvas { context, size in
            var context = context
            // Waves and stones are drawn past the edges.
            context.clip(to: Path(CGRect(origin: .zero, size: size)))
            let scale = size.height / (ceiling + Self.bed)
            // The rod reaches right, so the angler stands left of center to balance it.
            let middle = showsRod ? size.width * 0.4 : size.width / 2
            let riverbed = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: middle, ty: size.height - Self.bed * scale)
            let lift = floats ? max(0, depth - Angler.floatingLine) : 0
            // Bobs and tips a little once they're off the bottom.
            let drift = min(1, lift)
            let place = riverbed
                .translatedBy(x: 0, y: lift + Angler.floatingLine + 0.09 * drift * sin(time * 0.7))
                .rotated(by: 0.05 * drift * sin(time * 0.5 + 1))
                .translatedBy(x: 0, y: -Angler.floatingLine)

            let water = water(size: size, scale: scale)
            context.fill(water, with: .color(tint.opacity(0.45)))

            if floats {
                draw(Angler.farRing, in: context, place: place)
            }
            for part in Angler.behindRod {
                draw(part, in: context, place: place)
            }
            if floats {
                for part in Angler.nearRing {
                    draw(part, in: context, place: place)
                }
            }
            if showsRod {
                drawRod(in: context, place: place, scale: scale, landing: CGPoint(x: middle + 7.4 * scale, y: size.height - (depth + Self.bed) * scale))
            }
            // The hand closes over the rod.
            for part in Angler.inFrontOfRod {
                draw(part, in: context, place: place)
            }

            // In front of them too, so what's under the surface looks like it is.
            let surface = size.height - (depth + Self.bed) * scale
            context.fill(water, with: .linearGradient(Gradient(colors: [tint.opacity(0.4), tint.opacity(0.75)]),
                                                      startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: size.height)))
            drawLight(in: context, water: water, size: size, surface: surface)
            drawRiverbed(in: context, size: size, scale: scale)

            if let wadingDepth {
                let y = size.height - (wadingDepth + Self.bed) * scale
                // Broken around the angler, so it reads as behind them.
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: middle - 0.8 * scale, y: y))
                line.move(to: CGPoint(x: middle + 0.95 * scale, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(line, with: .color(wadingDepth < depth ? .white : .primary), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
            }
        }
    }

    /// Lit from the front, so every part rounds away into shadow behind.
    private func draw(_ part: Angler.Part, in context: GraphicsContext, place: CGAffineTransform) {
        let path = part.path.applying(place)
        let bounds = path.boundingRect
        let color = part.isFar ? part.color.mix(with: .black, by: 0.3) : part.color
        context.fill(path, with: .linearGradient(
            Gradient(stops: [.init(color: color.mix(with: .black, by: 0.42), location: 0),
                             .init(color: color, location: 0.55),
                             .init(color: color.mix(with: .white, by: part.isFar ? 0 : 0.22), location: 1)]),
            startPoint: CGPoint(x: bounds.minX, y: bounds.maxY), endPoint: CGPoint(x: bounds.maxX, y: bounds.minY + bounds.height * 0.3)))
    }

    private func drawRod(in context: GraphicsContext, place: CGAffineTransform, scale: CGFloat, landing: CGPoint) {
        // The line meets the water even when they tip.
        let tip = Angler.rodTip.applying(place)
        var line = Path()
        line.move(to: tip)
        line.addQuadCurve(to: landing, control: CGPoint(x: tip.x + (landing.x - tip.x) * 0.4, y: landing.y - (landing.y - tip.y) * 0.15))
        context.stroke(line, with: .color(.primary.opacity(0.4)), lineWidth: 0.75)
        let rod = Angler.rod.applying(place)
        // Thinner toward the tip.
        for step in 0..<8 {
            let end = 1 - Double(step) / 8
            context.stroke(rod.trimmedPath(from: 0, to: end), with: .color(.primary),
                           style: StrokeStyle(lineWidth: max(1, scale * (0.035 + 0.005 * Double(step))), lineCap: .round))
        }
        context.stroke(rod.trimmedPath(from: 0, to: 0.13), with: .color(Angler.cork), style: StrokeStyle(lineWidth: scale * 0.13, lineCap: .round))
        context.fill(Angler.reel.applying(place), with: .color(Color(white: 0.42)))
    }

    private func height(ofWaveAt x: CGFloat, scale: CGFloat) -> CGFloat {
        // Shallow water has no room for waves.
        let swell = min(2.2, depth * scale * 0.1)
        return swell * (sin(x / 30 - time * 0.45) + 0.35 * sin(x / 13 - time * 0.6 + 1))
    }

    private func water(size: CGSize, scale: CGFloat) -> Path {
        let surface = size.height - (depth + Self.bed) * scale
        var path = Path()
        path.move(to: CGPoint(x: -4, y: size.height + 4))
        for x in stride(from: CGFloat(-4), through: size.width + 4, by: 3) {
            path.addLine(to: CGPoint(x: x, y: surface + height(ofWaveAt: x, scale: scale)))
        }
        path.addLine(to: CGPoint(x: size.width + 4, y: size.height + 4))
        path.closeSubpath()
        return path
    }

    /// What makes it look like moving water: shafts of light, streaks carried by the current, and a bright surface.
    private func drawLight(in context: GraphicsContext, water: Path, size: CGSize, surface: CGFloat) {
        let deep = size.height - surface
        guard deep > 2 else { return }
        var inside = context
        inside.clip(to: water)

        for index in 0..<Int(size.width / 48) + 2 {
            let x = CGFloat(index) * 48 + 26 * Self.random(index, 1) + 5 * sin(time * 0.15 + Double(index))
            let width = 7 + 13 * Self.random(index, 2)
            let length = deep * (0.55 + 0.4 * Self.random(index, 3))
            var shaft = Path()
            shaft.addLines([CGPoint(x: x, y: surface - 4), CGPoint(x: x + width, y: surface - 4),
                            CGPoint(x: x + width * 1.7 - length * 0.3, y: surface + length), CGPoint(x: x - length * 0.3, y: surface + length)])
            shaft.closeSubpath()
            inside.fill(shaft, with: .linearGradient(Gradient(colors: [.white.opacity(0.13), .clear]),
                                                     startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: surface + length)))
        }

        let span = size.width + 80
        for index in 0..<Int(size.width * deep / 1100) + 3 {
            let below = Self.random(index, 4)
            // The current is faster near the top.
            let speed = 5 - 3 * below
            let x = (Self.random(index, 5) * span + time * speed).truncatingRemainder(dividingBy: span) - 40
            let y = surface + 5 + below * max(0, deep - 14) + 1.5 * sin(time * 0.3 + Double(index))
            let length = 12 + 26 * Self.random(index, 6)
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addQuadCurve(to: CGPoint(x: x + length, y: y), control: CGPoint(x: x + length * 0.45, y: y - 1.4))
            streak.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + length * 0.55, y: y + 1.4))
            inside.fill(streak, with: .color(.white.opacity(0.32 - 0.2 * below)))
        }

        // Twice the width that shows, since half of it is above the water.
        inside.stroke(water, with: .color(.white.opacity(0.55)), lineWidth: 2.5)
    }

    /// Stones along the bottom, in the same places every time.
    private func drawRiverbed(in context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let top = size.height - Self.bed * scale
        let color = tint.mix(with: .black, by: 0.42)
        context.fill(Path(CGRect(x: 0, y: top + scale * 0.12, width: size.width, height: size.height - top)), with: .color(color))
        var x = -0.3 * scale
        var index = 0
        while x < size.width {
            let width = scale * (0.4 + 0.75 * Self.random(index, 7))
            let height = scale * (0.24 + 0.2 * Self.random(index, 8))
            let stone = CGRect(x: x, y: top + scale * 0.14 - height / 2, width: width, height: height)
            let shade = color.mix(with: Color(white: 0.6), by: 0.12 + 0.2 * Self.random(index, 9))
            context.fill(Path(ellipseIn: stone), with: .linearGradient(Gradient(colors: [shade.mix(with: .white, by: 0.12), color]),
                                                                      startPoint: CGPoint(x: 0, y: stone.minY), endPoint: CGPoint(x: 0, y: stone.maxY)))
            x += width * 0.82
            index += 1
        }
    }

    /// The same scattered value from 0 to 1 every time, so nothing jumps between frames.
    private static func random(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }
}

/// The angler in feet, facing right. The origin is between their feet, and up is positive.
private enum Angler {
    struct Part {
        let path: Path
        let color: Color
        /// On the side away from us, so it's in shadow.
        var isFar = false
    }

    static let cork = Color(red: 0.76, green: 0.6, blue: 0.42)
    private static let skin = Color(red: 0.72, green: 0.52, blue: 0.4)
    private static let shirt = Color(red: 0.5, green: 0.53, blue: 0.57)
    private static let wader = Color(red: 0.58, green: 0.53, blue: 0.45)
    private static let boot = Color(red: 0.32, green: 0.28, blue: 0.25)
    private static let cap = Color(red: 0.4, green: 0.36, blue: 0.33)

    /// Farthest first.
    static let behindRod: [Part] = [
        // The far hand holds the line.
        Part(path: limb((0.2, 4.38), 0.2, (0.5, 3.72), 0.16).union(limb((0.5, 3.72), 0.16, (0.92, 3.5), 0.11)), color: shirt, isFar: true),
        Part(path: limb((0.95, 3.49), 0.11, (1.06, 3.5), 0.08), color: skin, isFar: true),
        // The far leg braces behind.
        Part(path: limb((-0.66, 0.27), 0.23, (-0.22, 0.14), 0.13), color: boot, isFar: true),
        Part(path: leg(hip: (-0.06, 3.05), knee: (-0.24, 1.72), ankle: (-0.66, 0.42)), color: wader, isFar: true),
        Part(path: limb((0.62, 0.27), 0.24, (1.1, 0.14), 0.13), color: boot),
        Part(path: leg(hip: (0.06, 3.05), knee: (0.52, 1.76), ankle: (0.6, 0.42)).union(limb((0.0, 3.3), 0.43, (0.0, 3.1), 0.42)), color: wader),
        // Neck and head.
        Part(path: limb((0.02, 4.6), 0.21, (0.1, 5.1), 0.17), color: skin, isFar: true),
        Part(path: limb((-0.06, 4.42), 0.36, (0.14, 4.4), 0.36).union(limb((0.0, 3.85), 0.42, (0.04, 4.2), 0.46)), color: shirt),
        Part(path: head, color: skin),
        Part(path: hair, color: boot),
        Part(path: Path(ellipseIn: CGRect(x: 0.05, y: 5.12, width: 0.1, height: 0.17)), color: skin, isFar: true),
        // Sunglasses.
        Part(path: limb((0.36, 5.32), 0.055, (0.44, 5.315), 0.05).union(limb((0.1, 5.31), 0.014, (0.36, 5.335), 0.018)), color: Color(white: 0.16)),
        Part(path: crown, color: cap),
        Part(path: limb((0.42, 5.44), 0.045, (0.84, 5.385), 0.025), color: cap, isFar: true),
        // Bib, straps and belt.
        Part(path: limb((0.0, 3.2), 0.44, (0.05, 3.85), 0.475).intersection(Path(CGRect(x: -1, y: 3.32, width: 2, height: 1.5))), color: wader),
        Part(path: limb((0.3, 4.2), 0.06, (0.08, 4.74), 0.055), color: boot),
        Part(path: limb((-0.4, 3.32), 0.06, (0.42, 3.32), 0.06), color: boot),
        // Folds where the waders bend.
        Part(path: crease((0.3, 1.92), (0.76, 1.8)).union(crease((0.34, 1.6), (0.74, 1.62))).union(crease((0.44, 0.72), (0.78, 0.68))), color: wader, isFar: true),
    ]

    static let inFrontOfRod: [Part] = [
        // A fist around the cork, then the sleeve in one piece so it bends at the elbow.
        Part(path: limb((0.88, 3.92), 0.1, (1.0, 3.95), 0.14).union(limb((0.98, 4.05), 0.05, (1.08, 4.03), 0.05)), color: skin),
        Part(path: limb((-0.03, 4.37), 0.24, (0.0, 4.05), 0.215)
            .union(limb((0.0, 4.05), 0.215, (0.07, 3.68), 0.165))
            .union(limb((0.07, 3.68), 0.165, (0.4, 3.755), 0.165))
            .union(limb((0.4, 3.755), 0.165, (0.84, 3.9), 0.115)), color: shirt),
        // Cuff, and the fold inside the elbow.
        Part(path: limb((0.8, 3.99), 0.03, (0.87, 3.81), 0.03), color: shirt, isFar: true),
        Part(path: crease((0.15, 3.76), (0.24, 3.9)), color: shirt, isFar: true),
    ]

    /// Where the water sits on them when they float.
    static let floatingLine = 3.92

    private static let ring = Color(red: 0.95, green: 0.45, blue: 0.13)
    static let farRing = Part(path: limb((-0.62, 4.12), 0.15, (0.7, 4.12), 0.15), color: ring, isFar: true)
    static let nearRing = [
        Part(path: limb((-0.66, 4.0), 0.21, (0.74, 4.0), 0.21), color: ring),
        Part(path: band(at: -0.62).union(band(at: 0.52)), color: Color(white: 0.95)),
    ]

    private static func band(at x: Double) -> Path {
        Path(CGRect(x: x, y: 3.79, width: 0.2, height: 0.42))
    }

    /// The profile, from the forehead down to the chin and back around the skull.
    private static let head: Path = {
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        var path = Path()
        path.move(to: point(0.44, 5.5))
        path.addQuadCurve(to: point(0.455, 5.31), control: point(0.49, 5.4))
        path.addQuadCurve(to: point(0.565, 5.175), control: point(0.49, 5.25))
        path.addQuadCurve(to: point(0.475, 5.135), control: point(0.57, 5.13))
        path.addQuadCurve(to: point(0.475, 5.075), control: point(0.515, 5.1))
        path.addQuadCurve(to: point(0.46, 5.02), control: point(0.505, 5.045))
        path.addQuadCurve(to: point(0.4, 4.9), control: point(0.5, 4.91))
        path.addQuadCurve(to: point(0.1, 5.03), control: point(0.25, 4.9))
        path.addQuadCurve(to: point(-0.1, 5.1), control: point(0.0, 5.02))
        path.addCurve(to: point(0.18, 5.72), control1: point(-0.2, 5.4), control2: point(-0.08, 5.72))
        path.addQuadCurve(to: point(0.44, 5.5), control: point(0.4, 5.7))
        path.closeSubpath()
        return path
    }()

    /// Short, and close to the skull behind the ear.
    private static let hair = head.intersection(Path { path in
        path.addLines([CGPoint(x: -0.4, y: 5.03), CGPoint(x: 0.0, y: 5.03), CGPoint(x: 0.06, y: 5.24), CGPoint(x: 0.17, y: 5.28),
                       CGPoint(x: 0.17, y: 5.6), CGPoint(x: -0.4, y: 5.6)])
        path.closeSubpath()
    })

    /// The top of the cap, cut level above the ears.
    private static let crown = Path(ellipseIn: CGRect(x: -0.16, y: 5.08, width: 0.68, height: 0.7))
        .intersection(Path(CGRect(x: -0.3, y: 5.4, width: 1.2, height: 0.5)))

    static let reel = Path(ellipseIn: CGRect(x: 0.72, y: 3.45, width: 0.26, height: 0.26))

    static let rodTip = CGPoint(x: 5.2, y: 7.5)

    static let rod: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0.74, y: 3.64))
        path.addQuadCurve(to: rodTip, control: CGPoint(x: 3.2, y: 6.6))
        return path
    }()

    private typealias Point = (x: Double, y: Double)

    /// Baggy at the thigh, with a calf, gathered at the boot.
    private static func leg(hip: Point, knee: Point, ankle: Point) -> Path {
        let calf = (x: knee.x + (ankle.x - knee.x) * 0.4 - 0.04, y: knee.y + (ankle.y - knee.y) * 0.4)
        return limb(hip, 0.4, knee, 0.28)
            .union(limb(knee, 0.28, calf, 0.27))
            .union(limb(calf, 0.27, ankle, 0.2))
    }

    private static func crease(_ a: Point, _ b: Point) -> Path {
        limb(a, 0.012, b, 0.03)
    }

    /// Two circles and everything between them, for a shape that tapers.
    private static func limb(_ a: Point, _ ra: Double, _ b: Point, _ rb: Double) -> Path {
        let angle = atan2(b.y - a.y, b.x - a.x)
        let lean = acos((ra - rb) / max(hypot(b.x - a.x, b.y - a.y), 0.001))
        var path = Path()
        path.addArc(center: CGPoint(x: a.x, y: a.y), radius: ra, startAngle: .radians(angle + lean),
                    endAngle: .radians(angle - lean + 2 * .pi), clockwise: false)
        path.addArc(center: CGPoint(x: b.x, y: b.y), radius: rb, startAngle: .radians(angle - lean),
                    endAngle: .radians(angle + lean), clockwise: false)
        path.closeSubpath()
        return path
    }
}

#Preview("Depths") {
    ScrollView {
        VStack(alignment: .leading, spacing: 32) {
            ForEach([0.4, 1.7, 3.4, 4.6, 7, 14], id: \.self) { depth in
                VStack(alignment: .leading) {
                    Text("\(depth.formatted()) ft")
                        .font(.headline)
                        .padding(.horizontal)
                    WaderScene(depth: depth, wadingDepth: 2.4)
                        .frame(height: 220)
                }
            }
        }
    }
}

#Preview("Side by side") {
    ScrollView {
        HStack(spacing: 8) {
            ForEach([6, 4.6, 2.9, 2.2, 1.7], id: \.self) { depth in
                WaderScene(depth: depth, ceiling: WaderScene.ceiling(for: 6, showsRod: false), showsRod: false)
            }
        }
        .frame(height: 150)
        .padding()
    }
}

#Preview("Dark") {
    ScrollView {
        WaderScene(depth: 1.7)
            .frame(height: 220)
    }
    .preferredColorScheme(.dark)
}
