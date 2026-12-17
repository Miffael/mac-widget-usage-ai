import AppKit
import QuartzCore

/// The resting drop, drawn by Core Animation.
///
/// The drop "breathes" all the time it sits on the edge. Redrawing that in SwiftUI
/// costs several percent of a CPU core around the clock, so the breathing is a
/// `CAShapeLayer` whose path animates between a relaxed and a swollen bell. The
/// system's render server runs that animation; the app does no work per frame.
/// SwiftUI draws only the liquid morph and the open panel, on top of this view.
final class DropLayerView: NSView {
    private let shape = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(shape)
        shape.shadowOpacity = 1
        shape.shadowOffset = .zero
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Same coordinates as SwiftUI: origin top-left.
    override var isFlipped: Bool { true }

    /// Never takes clicks: the SwiftUI view above handles them.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Places the drop and restarts its breathing.
    func configure(dropRect: CGRect, edge: ScreenEdge, fill: NSColor, glow: NSColor, glowRadius: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.frame = bounds
        shape.fillColor = fill.cgColor
        shape.shadowColor = glow.cgColor
        shape.shadowRadius = glowRadius

        let relaxed = Self.bellPath(dropRect: dropRect, edge: edge, swell: -1)
        let swollen = Self.bellPath(dropRect: dropRect, edge: edge, swell: 1)
        shape.path = relaxed
        CATransaction.commit()

        shape.removeAnimation(forKey: "breathing")
        let breathing = CABasicAnimation(keyPath: "path")
        breathing.fromValue = relaxed
        breathing.toValue = swollen
        breathing.duration = 1.7
        breathing.autoreverses = true
        breathing.repeatCount = .infinity
        breathing.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shape.add(breathing, forKey: "breathing")
    }

    func setColors(fill: NSColor, glow: NSColor, glowRadius: CGFloat) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        shape.fillColor = fill.cgColor
        shape.shadowColor = glow.cgColor
        shape.shadowRadius = glowRadius
        CATransaction.commit()
    }

    func setVisible(_ visible: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.isHidden = !visible
        CATransaction.commit()
    }

    /// The bell, a little deeper and narrower at `swell` 1, shallower and wider at -1.
    /// Both paths have the same number of points, so Core Animation can morph them.
    static func bellPath(dropRect: CGRect, edge: ScreenEdge, swell: CGFloat) -> CGPath {
        let fullAlong = edge.runsHorizontally ? dropRect.width : dropRect.height
        let fullDepth = edge.runsHorizontally ? dropRect.height : dropRect.width
        let along = fullAlong * (1 - 0.03 * swell)
        let depth = fullDepth * (0.92 + 0.08 * swell)
        let shift = (fullAlong - along) / 2
        let outline = LiquidOutline.bell(along: along, depth: depth, steps: 120).map { CGPoint(x: $0.x + shift, y: $0.y) }
        let points = LiquidOutline.placedClosed(outline, along: along + shift, in: dropRect, edge: edge)
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }
}

/// The panel's content view: the Core Animation drop below, the SwiftUI view on top.
final class ShellContainerView: NSView {
    let dropLayer: DropLayerView
    let hosting: ShellHostingView

    init(hosting: ShellHostingView) {
        self.hosting = hosting
        dropLayer = DropLayerView(frame: .zero)
        super.init(frame: .zero)
        for view in [dropLayer, hosting] as [NSView] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }
}
