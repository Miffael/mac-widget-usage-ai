import SwiftUI

/// Which vector glyph a usage module shows. Simple geometric marks drawn with
/// paths — no bitmaps, no app icons from disk.
public enum UsageGlyph: Sendable {
    /// A terracotta starburst.
    case claude
    /// A rainbow arch.
    case antigravity
    /// A plain gauge symbol for other providers.
    case generic
}

struct UsageGlyphView: View {
    let glyph: UsageGlyph

    var body: some View {
        switch glyph {
        case .claude: StarburstGlyph()
        case .antigravity: ArchGlyph()
        case .generic: Image(systemName: "gauge.with.dots.needle.50percent").resizable().scaledToFit()
        }
    }
}

/// Rays of alternating length around a centre, with round ends.
private struct StarburstGlyph: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let rays = 10
            var path = Path()
            for index in 0..<rays {
                let angle = Double(index) / Double(rays) * 2 * .pi - .pi / 2
                let outer = side * (index.isMultiple(of: 2) ? 0.46 : 0.36)
                let inner = side * 0.08
                path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            }
            context.stroke(
                path,
                with: .color(Color(red: 0.851, green: 0.467, blue: 0.341)),
                style: StrokeStyle(lineWidth: side * 0.11, lineCap: .round)
            )
        }
    }
}

/// A tall arch, stroked with a blue → green → yellow → red gradient.
private struct ArchGlyph: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: origin.x + x * side, y: origin.y + y * side)
            }
            var path = Path()
            path.move(to: point(0.14, 0.88))
            path.addCurve(to: point(0.5, 0.12), control1: point(0.18, 0.5), control2: point(0.34, 0.12))
            path.addCurve(to: point(0.86, 0.88), control1: point(0.66, 0.12), control2: point(0.82, 0.5))
            let gradient = Gradient(colors: [
                Color(red: 0.26, green: 0.52, blue: 0.96),
                Color(red: 0.20, green: 0.66, blue: 0.33),
                Color(red: 0.98, green: 0.74, blue: 0.02),
                Color(red: 0.92, green: 0.26, blue: 0.21),
            ])
            context.stroke(
                path,
                with: .linearGradient(gradient, startPoint: point(0.1, 0.9), endPoint: point(0.9, 0.9)),
                style: StrokeStyle(lineWidth: side * 0.17, lineCap: .round)
            )
        }
    }
}
