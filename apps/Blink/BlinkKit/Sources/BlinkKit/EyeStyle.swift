// © Pexilim
import SwiftUI

/// How the user wants Blink's eyes to look (Settings › Blink's Eyes). Moods still change the pose; these change the look.
public enum EyeStyle {
    public static let shapeKey = "eyes.shape"
    public static let colourKey = "eyes.colour"
    public static let sizeKey = "eyes.size"
    public static let blinksKey = "eyes.blinks"

    public enum Shape: String, CaseIterable, Identifiable, Sendable {
        case pill, round, wide, square, cat, diamond, heart, star
        public var id: Self { self }
        public var title: String { rawValue.capitalized }
        /// Eye width for a given height: the pill is the original.
        public var widthRatio: CGFloat {
            switch self {
            case .pill: 0.6
            case .round: 0.85
            case .wide: 1.1
            case .square: 0.85
            case .cat: 0.5
            case .diamond: 0.8
            case .heart, .star: 1.05
            }
        }

        /// The outline at full openness; moods squash it and cut lids and bites out of it.
        func outline(in r: CGRect) -> Path {
            switch self {
            case .pill, .wide: Path(roundedRect: r, cornerRadius: min(r.width, r.height) / 2, style: .continuous)
            case .round: Path(ellipseIn: r)
            case .square: Path(roundedRect: r, cornerRadius: min(r.width, r.height) * 0.22, style: .continuous)
            case .cat:
                Path { p in // an almond standing up
                    p.move(to: CGPoint(x: r.midX, y: r.minY))
                    p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX + r.width * 0.15, y: r.midY))
                    p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX - r.width * 0.15, y: r.midY))
                }
            case .diamond:
                Path { p in
                    p.addLines([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.midY),
                                CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)])
                    p.closeSubpath()
                }
            case .heart:
                Path { p in
                    let w = r.width, h = r.height
                    p.move(to: CGPoint(x: r.midX, y: r.maxY))
                    p.addCurve(to: CGPoint(x: r.minX, y: r.minY + h * 0.3),
                               control1: CGPoint(x: r.midX - w * 0.1, y: r.maxY - h * 0.2),
                               control2: CGPoint(x: r.minX, y: r.minY + h * 0.6))
                    p.addArc(center: CGPoint(x: r.minX + w * 0.25, y: r.minY + h * 0.3), radius: w * 0.25,
                             startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    p.addArc(center: CGPoint(x: r.minX + w * 0.75, y: r.minY + h * 0.3), radius: w * 0.25,
                             startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    p.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                               control1: CGPoint(x: r.maxX, y: r.minY + h * 0.6),
                               control2: CGPoint(x: r.midX + w * 0.1, y: r.maxY - h * 0.2))
                }
            case .star:
                Path { p in
                    let c = CGPoint(x: r.midX, y: r.midY), outer = min(r.width, r.height) / 2, inner = outer * 0.45
                    p.addLines((0..<10).map { i in
                        let a = Double(i) * .pi / 5 - .pi / 2, rad = i.isMultiple(of: 2) ? outer : inner
                        return CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
                    })
                    p.closeSubpath()
                }
            }
        }
    }

    public enum Colour: String, CaseIterable, Identifiable, Sendable {
        case mood, white, blue, green, pink, orange
        public var id: Self { self }
        public var title: String { self == .mood ? "Mood" : rawValue.capitalized }
        /// nil: follow the mood's own colour.
        public var color: Color? {
            switch self {
            case .mood: nil
            case .white: .white
            case .blue: .blue
            case .green: .green
            case .pink: .pink
            case .orange: .orange
            }
        }
    }

    public enum Size: String, CaseIterable, Identifiable, Sendable {
        case small, medium, large
        public var id: Self { self }
        public var title: String { rawValue.capitalized }
        public var scale: CGFloat {
            switch self {
            case .small: 0.8
            case .medium: 1
            case .large: 1.2
            }
        }
    }
}
