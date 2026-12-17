import SwiftUI

/// The liquid body of the shell: the drop, the panel, and the growth between them.
///
/// `progress` is 0 for the drop and 1 for the panel. It is animatable, so SwiftUI
/// calls `body` for every frame of the open/close spring:
/// - at 0 only the level mark is drawn: the resting, breathing drop body is a Core
///   Animation layer below this view (`DropLayerView`), unless `drawsRestingBody`;
/// - at 1 the panel is drawn as a crisp edge shape;
/// - in between the drop itself grows. Its frame moves from the drop's frame to the
///   panel's frame, and inside that frame the bell outline swells into the panel
///   outline. Both outlines are sampled along the same rays from the middle of their
///   base on the edge, so every point of the outline only moves outwards along its
///   ray: the drop inflates, nothing slides around the outline.
struct LiquidSilhouette: View, Animatable {
    var edge: ScreenEdge
    var dropRect: CGRect
    var panelRect: CGRect
    var progress: CGFloat
    /// Draw the resting drop here too: for PNG snapshots (no layer there) and while
    /// the shell is open or closing (the layer is hidden then).
    var drawsRestingBody = false
    var fill: Color
    var levelTint: Color
    /// Halo of the drop and shadow of the panel; one fades into the other.
    var dropGlow: Color = .clear
    var dropGlowRadius: CGFloat = 0
    var panelShadow: Color = .clear

    /// Progress and the panel frame both animate: the panel also resizes smoothly
    /// when its page changes (cards ↔ settings).
    nonisolated var animatableData: AnimatablePair<CGFloat, CGRect.AnimatableData> {
        get { AnimatablePair(progress, panelRect.animatableData) }
        set {
            progress = newValue.first
            panelRect.animatableData = newValue.second
        }
    }

    private var openness: CGFloat { min(max(progress, 0), 1) }

    var body: some View {
        Canvas { context, _ in
            if abs(progress) < 0.001 {
                drawRestingDrop(in: &context)
            } else if abs(progress - 1) < 0.001 {
                drawPanel(in: &context)
            } else {
                context.fill(growingPath(), with: .color(fill))
            }
        }
        .shadow(color: dropGlow.opacity(Double(1 - openness)), radius: dropGlowRadius)
        .shadow(color: panelShadow.opacity(Double(openness)), radius: 10, y: 3)
    }

    // MARK: Drawing

    private var dropAlong: CGFloat { edge.runsHorizontally ? dropRect.width : dropRect.height }
    private var dropDepth: CGFloat { edge.runsHorizontally ? dropRect.height : dropRect.width }

    private func drawRestingDrop(in context: inout GraphicsContext) {
        if drawsRestingBody {
            let points = LiquidOutline.placedClosed(LiquidOutline.bell(along: dropAlong, depth: dropDepth),
                                                    along: dropAlong, in: dropRect, edge: edge)
            context.fill(LiquidOutline.polygon(points), with: .color(fill))
        }
        // The level mark: a small glowing dot in the belly of the drop.
        let center = LiquidOutline.place(CGPoint(x: dropAlong / 2, y: dropDepth * 0.4), in: dropRect, edge: edge)
        let radius: CGFloat = 2.8
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: levelTint.opacity(0.9), radius: 3))
            layer.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)),
                       with: .color(levelTint))
        }
    }

    private func drawPanel(in context: inout GraphicsContext) {
        let shape = EdgeShape(edge: edge, shoulder: ShellMetrics.panelShoulder, cornerRadius: ShellMetrics.panelCornerRadius)
        context.fill(shape.path(in: panelRect), with: .color(fill))
    }

    /// The growing drop at the current progress.
    private func growingPath() -> Path {
        // The frame grows from the drop to the panel. The spring may overshoot a
        // little past 1, which makes the panel wobble like liquid before it settles.
        let p = progress
        let frame = CGRect(x: dropRect.minX + (panelRect.minX - dropRect.minX) * p,
                           y: dropRect.minY + (panelRect.minY - dropRect.minY) * p,
                           width: max(1, dropRect.width + (panelRect.width - dropRect.width) * p),
                           height: max(1, dropRect.height + (panelRect.height - dropRect.height) * p))
        let along = edge.runsHorizontally ? frame.width : frame.height
        let depth = edge.runsHorizontally ? frame.height : frame.width
        // The bell squares off into the panel during the first half of the growth.
        let blend = Self.smoothstep(openness / 0.55)

        let angles = LiquidOutline.rayAngles
        let bell = LiquidOutline.radii(LiquidOutline.bell(along: along, depth: depth), along: along, angles: angles)
        let panel = LiquidOutline.radii(
            LiquidOutline.panel(along: along, depth: depth,
                                shoulder: ShellMetrics.panelShoulder, cornerRadius: ShellMetrics.panelCornerRadius),
            along: along, angles: angles)
        let outline = angles.indices.map { index in
            let r = bell[index] + (panel[index] - bell[index]) * blend
            return CGPoint(x: along / 2 + r * cos(angles[index]), y: r * sin(angles[index]))
        }
        return LiquidOutline.polygon(LiquidOutline.placedClosed(outline, along: along, in: frame, edge: edge))
    }

    private static func smoothstep(_ x: CGFloat) -> CGFloat {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
