import SwiftUI

/// A shape glued to a screen edge, like the MacBook notch: the side that touches the
/// edge flares out with concave "shoulders", the far side has rounded corners.
///
/// It is drawn once for the top edge (along = x, depth = y) and mapped onto the
/// real edge, so every edge gets the same outline.
public struct EdgeShape: Shape {
    public var edge: ScreenEdge
    public var shoulder: CGFloat
    public var cornerRadius: CGFloat

    public init(edge: ScreenEdge, shoulder: CGFloat = 6, cornerRadius: CGFloat) {
        self.edge = edge
        self.shoulder = shoulder
        self.cornerRadius = cornerRadius
    }

    public var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, cornerRadius) }
        set { (shoulder, cornerRadius) = (newValue.first, newValue.second) }
    }

    public func path(in rect: CGRect) -> Path {
        let along = edge.runsHorizontally ? rect.width : rect.height
        let depth = edge.runsHorizontally ? rect.height : rect.width

        // (a, d) = distance along the edge, distance away from it.
        func p(_ a: CGFloat, _ d: CGFloat) -> CGPoint {
            switch edge {
            case .top: CGPoint(x: rect.minX + a, y: rect.minY + d)
            case .bottom: CGPoint(x: rect.minX + a, y: rect.maxY - d)
            case .left: CGPoint(x: rect.minX + d, y: rect.minY + a)
            case .right: CGPoint(x: rect.maxX - d, y: rect.minY + a)
            }
        }

        let s = max(0, min(shoulder, along / 4, depth / 2))
        let r = max(0, min(cornerRadius, (along - 2 * s) / 2, depth - s))

        var path = Path()
        path.move(to: p(0, 0))
        path.addArc(tangent1End: p(s, 0), tangent2End: p(s, s), radius: s)
        path.addLine(to: p(s, depth - r))
        path.addArc(tangent1End: p(s, depth), tangent2End: p(s + r, depth), radius: r)
        path.addLine(to: p(along - s - r, depth))
        path.addArc(tangent1End: p(along - s, depth), tangent2End: p(along - s, depth - r), radius: r)
        path.addLine(to: p(along - s, s))
        path.addArc(tangent1End: p(along - s, 0), tangent2End: p(along, 0), radius: s)
        path.closeSubpath()
        return path
    }
}
