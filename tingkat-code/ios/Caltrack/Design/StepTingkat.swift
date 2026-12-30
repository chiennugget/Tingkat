import CaltrackCore
import SwiftUI
import WidgetKit

// The parts of the steps tingkat, for the Activity tab and the Steps widget.

extension StepMood {
    /// For VoiceOver, where the face can't be seen.
    var words: String {
        switch self {
        case .asleep: "Still asleep"
        case .awake: "Awake and smiling"
        case .nearly: "Nearly there"
        case .reached: "Goal reached"
        }
    }
}

extension Double {
    /// "3.4", always with one decimal.
    var kilometres: String { formatted(.number.precision(.fractionLength(1))) }
}

extension WidgetRenderingMode {
    /// Tinted and clear Home Screens keep only how see-through each part is, so the parts have to differ by that.
    var isPlain: Bool { self != .fullColor }
}

extension TehTarik {
    fileprivate enum Plain {
        static let tins = [Color.primary.opacity(0.3), .primary.opacity(0.24), .primary.opacity(0.18)]
        static let rim = Color.primary.opacity(0.55), lid = Color.primary.opacity(0.4), knob = Color.primary.opacity(0.65)
    }
}

/// A rim with a tin hanging from it.
struct Tin<Content: View>: View {
    private var index: Int, isLast: Bool, content: Content
    @Environment(\.widgetRenderingMode) private var mode

    init(_ index: Int, isLast: Bool = false, @ViewBuilder content: () -> Content) {
        (self.index, self.isLast, self.content) = (index, isLast, content())
    }

    var body: some View {
        let radius = isLast ? 18.0 : 9.0
        VStack(spacing: 0) {
            Capsule().fill(mode.isPlain ? TehTarik.Plain.rim : TehTarik.rim).frame(height: 3)
            content.background(mode.isPlain ? TehTarik.Plain.tins[index] : TehTarik.tins[index])
                .clipShape(.rect(bottomLeadingRadius: radius, bottomTrailingRadius: radius)).padding(.horizontal, 3)
        }
    }
}

/// The lid as it rests in each mood. `overTin` adds the dark of the open tin behind it.
struct TehTarikLid: View {
    var mood: StepMood
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let (lift, tilt) = switch mood {
        case .asleep, .awake: (0.0, 0.0)
        case .nearly: (3.0, 3.0)
        case .reached: (5.0, 5.5)
        }
        Lid(color: mode.isPlain ? TehTarik.Plain.lid : TehTarik.lid, knob: mode.isPlain ? TehTarik.Plain.knob : TehTarik.knob)
            .rotationEffect(.degrees(-tilt), anchor: Self.hinge).offset(y: -lift)
    }

    nonisolated static let hinge = UnitPoint(x: 0.05, y: 0.8)
}

extension View {
    func overTin(_ mood: StepMood) -> some View {
        background(alignment: .bottom) {
            if mood == .nearly || mood == .reached { OpenTin().frame(height: 9).padding(.horizontal, 12) }
        }
    }
}

private struct OpenTin: View {
    @Environment(\.widgetRenderingMode) private var mode
    // In one colour the gap itself is enough.
    var body: some View { if !mode.isPlain { Opening().fill(TehTarik.inside) } }
}

private struct Opening: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height))
        }
    }
}

/// Two z's drifting off the lid.
struct Snore: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            z(9, line: 2.4)
            z(12, line: 3.2).offset(x: 15, y: -20)
        }
        .frame(width: 30, height: 36, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }

    private func z(_ w: Double, line: Double) -> some View {
        Path { p in p.addLines([.zero, CGPoint(x: w, y: 0), CGPoint(x: 0, y: w * 1.1), CGPoint(x: w, y: w * 1.1)]) }
            .stroke(.tint, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)).frame(width: w, height: w * 1.1)
    }
}

/// Eyes 34 points either side of the mouth, drawn around the middle of the tin.
struct Face: View {
    var mood: StepMood
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let isPlain = mode.isPlain
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2 - 2.8)
            context.scaleBy(x: 1.22, y: 1.22)
            let ink = GraphicsContext.Shading.color(isPlain ? .primary : TehTarik.ink)
            func line(_ from: CGPoint, _ to: CGPoint, bend: CGPoint, _ width: Double) {
                let path = Path { $0.move(to: from); $0.addQuadCurve(to: to, control: bend) }
                context.stroke(path, with: ink, style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func dot(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ shading: GraphicsContext.Shading) {
                context.fill(Path(ellipseIn: CGRect(x: x - w, y: y - h, width: w * 2, height: h * 2)), with: shading)
            }
            /// A highlight, or in one colour a hole, since white on white wouldn't show.
            func glint(_ x: Double, _ y: Double) {
                if isPlain { context.blendMode = .destinationOut }
                dot(x, y, 2.5, 2.5, .color(.white))
                context.blendMode = .normal
            }
            func smile(_ half: Double, from y: Double, depth: Double, _ width: Double) {
                line(CGPoint(x: -half, y: y), CGPoint(x: half, y: y), bend: CGPoint(x: 0, y: y + depth), width)
            }
            for x in [-34.0, 34] {
                switch mood {
                case .asleep: line(CGPoint(x: x - 8, y: -1), CGPoint(x: x + 8, y: -1), bend: CGPoint(x: x, y: 7), 3.2)
                case .awake: dot(x, 0, 6, 6, ink)
                case .nearly:
                    dot(x, 0, 8, 8, ink)
                    glint(x + 2.6, -3)
                case .reached:
                    line(CGPoint(x: x - 8, y: 3), CGPoint(x: x + 8, y: 3), bend: CGPoint(x: x, y: -9), 3.6)
                    dot(x < 0 ? -56 : 56, 7, 7, 4.5, .color(isPlain ? .primary.opacity(0.4) : TehTarik.blush.opacity(0.6)))
                }
            }
            switch mood {
            case .asleep: smile(5, from: 4, depth: 3.5, 3)
            case .awake: smile(8, from: 1, depth: 8, 3.2)
            case .nearly: smile(11, from: 0, depth: 12, 3.4)
            case .reached:
                let mouth = Path { p in
                    p.move(to: CGPoint(x: -12, y: -3))
                    p.addLine(to: CGPoint(x: 12, y: -3))
                    p.addQuadCurve(to: CGPoint(x: 0, y: 13), control: CGPoint(x: 12, y: 13))
                    p.addQuadCurve(to: CGPoint(x: -12, y: -3), control: CGPoint(x: -12, y: 13))
                    p.closeSubpath()
                }
                context.fill(mouth, with: ink)
                context.stroke(mouth, with: ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                let tongue = Path { p in
                    p.move(to: CGPoint(x: -7, y: 9.5))
                    p.addQuadCurve(to: CGPoint(x: 7, y: 9.5), control: CGPoint(x: 0, y: 3))
                    p.addQuadCurve(to: CGPoint(x: -7, y: 9.5), control: CGPoint(x: 0, y: 14))
                }
                if !isPlain { context.fill(tongue, with: .color(TehTarik.blush)) }
            }
        }
        .frame(width: 170, height: 42)
    }
}
