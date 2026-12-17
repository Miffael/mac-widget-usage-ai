import CoreGraphics
import Foundation

/// The screen edge the drop is glued to.
public enum ScreenEdge: String, Codable, Sendable, CaseIterable {
    case top, bottom, left, right

    /// True for the top and bottom edges, which run horizontally.
    public var runsHorizontally: Bool { self == .top || self == .bottom }
}

/// Where the drop lives: which screen, which edge, and how far along that edge.
public struct EdgePlacement: Codable, Sendable, Equatable {
    public var edge: ScreenEdge
    /// Position of the drop's centre along the edge, 0...1. For the top and bottom
    /// edges 0 is the left end; for the left and right edges 0 is the bottom end.
    public var fraction: Double
    /// `NSScreenNumber` of the display; nil means the main display.
    public var screenID: UInt32?

    public init(edge: ScreenEdge, fraction: Double, screenID: UInt32? = nil) {
        self.edge = edge
        self.fraction = min(max(fraction, 0), 1)
        self.screenID = screenID
    }

    public static let `default` = EdgePlacement(edge: .right, fraction: 0.5)
}

/// Pure geometry in AppKit screen coordinates (origin bottom-left, y up).
/// No AppKit types, so it is easy to test.
public enum EdgeGeometry {
    /// A shape glued to an edge is described by its length along the edge and its
    /// depth away from it. This turns that into a window size.
    public static func size(along: CGFloat, depth: CGFloat, edge: ScreenEdge) -> CGSize {
        edge.runsHorizontally ? CGSize(width: along, height: depth) : CGSize(width: depth, height: along)
    }

    /// The window frame for a shape of `size` glued to `placement.edge` of `screen`.
    /// The shape is centred on the placement point and kept fully on the screen.
    public static func frame(size: CGSize, placement: EdgePlacement, screen: CGRect) -> CGRect {
        let t = CGFloat(placement.fraction)
        var origin = CGPoint.zero
        switch placement.edge {
        case .top, .bottom:
            origin.x = clamp(screen.minX + t * screen.width - size.width / 2, screen.minX, screen.maxX - size.width)
            origin.y = placement.edge == .top ? screen.maxY - size.height : screen.minY
        case .left, .right:
            origin.y = clamp(screen.minY + t * screen.height - size.height / 2, screen.minY, screen.maxY - size.height)
            origin.x = placement.edge == .left ? screen.minX : screen.maxX - size.width
        }
        return CGRect(origin: origin, size: size)
    }

    /// The edge closest to `point`, and where along it the point is.
    /// Used when the user lets go of the drop after dragging it.
    public static func nearestPlacement(to point: CGPoint, screen: CGRect, screenID: UInt32? = nil) -> EdgePlacement {
        let distances: [(ScreenEdge, CGFloat)] = [
            (.top, screen.maxY - point.y),
            (.bottom, point.y - screen.minY),
            (.left, point.x - screen.minX),
            (.right, screen.maxX - point.x),
        ]
        let edge = distances.min { $0.1 < $1.1 }!.0
        let fraction = edge.runsHorizontally
            ? (point.x - screen.minX) / screen.width
            : (point.y - screen.minY) / screen.height
        return EdgePlacement(edge: edge, fraction: Double(fraction), screenID: screenID)
    }

    static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        high < low ? low : min(max(value, low), high)
    }
}

/// Where the window and the shapes inside it go.
///
/// The window is larger than the shape: a `margin` on the three sides away from the
/// edge leaves room for the shadow and for the liquid to flow. The open window also
/// contains the drop, so the drop can grow into the panel in place.
public struct ShellLayout: Equatable, Sendable {
    /// Window frame in screen coordinates (origin bottom-left).
    public var window: CGRect
    /// The drop, in the window's view coordinates (origin top-left).
    public var drop: CGRect
    /// The shape shown in this state (the drop or the panel), in view coordinates.
    public var shape: CGRect
}

public extension EdgeGeometry {
    /// `shapeTop` (left and right edges only) pins the top of the shape to that screen
    /// y, so the panel hangs down from there instead of being centred on the drop.
    static func layout(screen: CGRect, placement: EdgePlacement, dropSize: CGSize, shapeSize: CGSize,
                       margin: CGFloat, shapeTop: CGFloat? = nil) -> ShellLayout {
        let dropFrame = frame(size: dropSize, placement: placement, screen: screen)
        var shapeFrame = frame(size: shapeSize, placement: placement, screen: screen)
        if let shapeTop, !placement.edge.runsHorizontally {
            shapeFrame.origin.y = clamp(shapeTop - shapeSize.height, screen.minY, screen.maxY - shapeSize.height)
        }
        let window = windowFrame(around: shapeFrame.union(dropFrame), edge: placement.edge, margin: margin)
        return ShellLayout(window: window, drop: viewRect(dropFrame, in: window), shape: viewRect(shapeFrame, in: window))
    }

    /// Where the top of an open panel goes on a left or right edge: level with the top
    /// of the drop, so the panel opens downwards. When the drop sits too low for the
    /// tallest page to fit above `bounds.minY`, the top moves up just enough. Every
    /// page uses the same top, so switching pages never moves it.
    static func panelTop(dropTop: CGFloat, tallest: CGFloat, bounds: CGRect) -> CGFloat {
        min(max(dropTop, bounds.minY + tallest), bounds.maxY)
    }

    /// `rect` grown by `margin` on every side except the one on the screen edge.
    static func windowFrame(around rect: CGRect, edge: ScreenEdge, margin: CGFloat) -> CGRect {
        var frame = rect.insetBy(dx: -margin, dy: -margin)
        switch edge {
        case .top: frame.size.height -= margin
        case .bottom: frame.origin.y += margin; frame.size.height -= margin
        case .left: frame.origin.x += margin; frame.size.width -= margin
        case .right: frame.size.width -= margin
        }
        return frame
    }

    /// A screen rect (origin bottom-left) in the view coordinates of `window` (origin top-left).
    static func viewRect(_ rect: CGRect, in window: CGRect) -> CGRect {
        CGRect(x: rect.minX - window.minX, y: window.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The same place on screen, moved from one window's view coordinates to another's.
    static func convert(_ rect: CGRect, from source: CGRect, to target: CGRect) -> CGRect {
        rect.offsetBy(dx: source.minX - target.minX, dy: target.maxY - source.maxY)
    }
}
