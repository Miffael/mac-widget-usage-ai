import CoreGraphics
import SwiftUI

/// Outlines of the drop and the panel as point lists, so one can grow into the other.
///
/// Both outlines are built for the top edge first ("canonical": `x` runs along the
/// edge, `y` goes away from it) and walk from the left foot to the right foot. For
/// the growth they are sampled on the same rays from the middle of their base
/// (`radii`), then placed on the real edge.
enum LiquidOutline {
    /// Points per outline used for the morph.
    static let samples = 220
    /// How far the filled area reaches past the screen edge, so the shape always
    /// meets the edge with no seam (the window crops the part past the edge).
    static let edgeOverlap: CGFloat = 40

    // MARK: Canonical outlines

    /// The drop: a bell that hangs from the edge — concave shoulders that flare into
    /// the edge and a round, parabola-like belly.
    static func bell(along: CGFloat, depth: CGFloat, steps: Int = 300) -> [CGPoint] {
        let k: CGFloat = 4.2
        let floor = exp(-k)
        return (0...steps).map { index in
            let u = CGFloat(index) / CGFloat(steps)
            let x = 2 * u - 1
            let d = depth * (exp(-k * x * x) - floor) / (1 - floor)
            return CGPoint(x: u * along, y: d)
        }
    }

    /// The panel: the edge-glued rounded shape of `EdgeShape`.
    static func panel(along: CGFloat, depth: CGFloat, shoulder: CGFloat, cornerRadius: CGFloat) -> [CGPoint] {
        let path = EdgeShape(edge: .top, shoulder: shoulder, cornerRadius: cornerRadius)
            .path(in: CGRect(x: 0, y: 0, width: along, height: depth))
        return flatten(path)
    }

    // MARK: Rays

    /// Directions of the rays from the middle of the base, from the left foot (π)
    /// to the right foot (0), in canonical coordinates. Rays are denser near the
    /// feet: there the small shoulders are far from the middle and would otherwise
    /// fall between two rays and look cut.
    static let rayAngles: [CGFloat] = (0..<rayCount).map { index in
        let t = CGFloat(index) / CGFloat(rayCount - 1)
        let eased = t - sin(2 * .pi * t) / (2 * .pi)  // slope 0 at both ends
        return .pi * (1 - eased)
    }
    static let rayCount = 360

    /// How far the outline is from the middle of its base, `(along / 2, 0)`, along
    /// each ray. The drop and the panel are both "star-shaped" from that point (each
    /// ray crosses the outline once), so two outlines sampled on the same rays can
    /// blend point by point without any point sliding along the outline.
    static func radii(_ outline: [CGPoint], along: CGFloat, angles: [CGFloat]) -> [CGFloat] {
        // Dense, evenly spaced points, so straight sides are not skipped between rays.
        let dense = resample(outline, count: 900)
        let center = CGPoint(x: along / 2, y: 0)
        var polar = dense.map { point -> (angle: CGFloat, radius: CGFloat) in
            let dx = point.x - center.x, dy = max(point.y, 0)
            return (atan2(dy, dx), hypot(dx, dy))
        }
        // Walking from the left foot to the right foot the angle falls from π to 0.
        polar.sort { $0.angle > $1.angle }
        var result: [CGFloat] = []
        result.reserveCapacity(angles.count)
        var index = 0
        for angle in angles {
            while index < polar.count - 2 && polar[index + 1].angle > angle { index += 1 }
            let a = polar[index], b = polar[min(index + 1, polar.count - 1)]
            let span = a.angle - b.angle
            let t = span > 1e-6 ? min(max((a.angle - angle) / span, 0), 1) : 0
            result.append(a.radius + (b.radius - a.radius) * t)
        }
        return result
    }

    // MARK: Helpers

    /// Turns a path into a dense polyline. The closing segment (along the edge) is
    /// left out: outlines are open, from foot to foot.
    static func flatten(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        var current = CGPoint.zero
        path.forEach { element in
            switch element {
            case .move(let to), .line(let to):
                points.append(to)
                current = to
            case .quadCurve(let to, let control):
                for step in 1...12 {
                    let t = CGFloat(step) / 12
                    let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
                    points.append(CGPoint(x: a * current.x + b * control.x + c * to.x,
                                          y: a * current.y + b * control.y + c * to.y))
                }
                current = to
            case .curve(let to, let control1, let control2):
                for step in 1...16 {
                    let t = CGFloat(step) / 16
                    let mt = 1 - t
                    let a = mt * mt * mt, b = 3 * mt * mt * t, c = 3 * mt * t * t, d = t * t * t
                    points.append(CGPoint(x: a * current.x + b * control1.x + c * control2.x + d * to.x,
                                          y: a * current.y + b * control1.y + c * control2.y + d * to.y))
                }
                current = to
            case .closeSubpath:
                break
            }
        }
        return points
    }

    /// `count` points spread evenly along the polyline, first and last kept.
    static func resample(_ points: [CGPoint], count: Int) -> [CGPoint] {
        guard points.count > 1, count > 1 else { return points }
        var lengths: [CGFloat] = [0]
        for index in 1..<points.count {
            lengths.append(lengths[index - 1] + hypot(points[index].x - points[index - 1].x,
                                                     points[index].y - points[index - 1].y))
        }
        let total = lengths.last!
        guard total > 0 else { return Array(repeating: points[0], count: count) }

        var result: [CGPoint] = []
        result.reserveCapacity(count)
        var segment = 1
        for index in 0..<count {
            let target = total * CGFloat(index) / CGFloat(count - 1)
            while segment < points.count - 1 && lengths[segment] < target { segment += 1 }
            let start = lengths[segment - 1], end = lengths[segment]
            let t = end > start ? (target - start) / (end - start) : 0
            let a = points[segment - 1], b = points[segment]
            result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        }
        return result
    }

    /// Places a canonical point (`x` along the edge, `y` away from it) in `rect`
    /// (SwiftUI coordinates, y down) for the given screen edge.
    static func place(_ point: CGPoint, in rect: CGRect, edge: ScreenEdge) -> CGPoint {
        switch edge {
        case .top: CGPoint(x: rect.minX + point.x, y: rect.minY + point.y)
        case .bottom: CGPoint(x: rect.minX + point.x, y: rect.maxY - point.y)
        case .left: CGPoint(x: rect.minX + point.y, y: rect.minY + point.x)
        case .right: CGPoint(x: rect.maxX - point.y, y: rect.minY + point.x)
        }
    }

    /// Canonical outline closed past the edge, placed in `rect`.
    static func placedClosed(_ outline: [CGPoint], along: CGFloat, in rect: CGRect, edge: ScreenEdge) -> [CGPoint] {
        let closing = [CGPoint(x: along, y: -edgeOverlap), CGPoint(x: 0, y: -edgeOverlap)]
        return (outline + closing).map { place($0, in: rect, edge: edge) }
    }

    static func lerp(_ a: [CGPoint], _ b: [CGPoint], _ t: CGFloat) -> [CGPoint] {
        zip(a, b).map { CGPoint(x: $0.x + ($1.x - $0.x) * t, y: $0.y + ($1.y - $0.y) * t) }
    }

    static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}
