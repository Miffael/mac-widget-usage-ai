import SwiftUI

/// A soft-UI surface: a shape in the base colour whose depth is drawn with shadows
/// along its outline.
///
/// `depth` runs from -1 to 1:
/// - `1`: raised — a highlight outside the top-left edge, a shade outside the
///   bottom-right edge, so the surface stands one level closer;
/// - `0`: flat — no shadows, the surface melts into what is under it;
/// - `-1`: sunken — the shade falls inside the top-left edge and the highlight
///   inside the bottom-right edge, so the surface sits one level deeper.
///
/// `depth` is animatable, so a raised button can sink into a bar and back.
public struct SoftSurface<S: Shape>: View, Animatable {
    public var shape: S
    public var depth: CGFloat
    /// Shadow size: blur radius and offset scale with it.
    public var elevation: CGFloat

    @Environment(\.colorScheme) private var scheme

    public init(_ shape: S, depth: CGFloat, elevation: CGFloat = 6) {
        self.shape = shape
        self.depth = depth
        self.elevation = elevation
    }

    nonisolated public var animatableData: CGFloat {
        get { depth }
        set { depth = newValue }
    }

    public var body: some View {
        let palette = SoftPalette(scheme)
        let raised = min(max(depth, 0), 1)
        let sunken = min(max(-depth, 0), 1)
        let outer = elevation
        let inner = elevation * 0.7

        // An inner shadow with zero opacity still lightens the fill, so the inner
        // shadows are only added when the surface is actually sunken.
        let fill = sunken > 0.001
            ? AnyShapeStyle(
                palette.base
                    .shadow(.inner(color: palette.shade.opacity(sunken), radius: inner, x: inner * 0.7, y: inner * 0.7))
                    .shadow(.inner(color: palette.highlight.opacity(sunken), radius: inner, x: -inner * 0.7, y: -inner * 0.7))
            )
            : AnyShapeStyle(palette.base)

        shape
            .fill(fill)
            .shadow(color: palette.shade.opacity(raised), radius: outer, x: outer * 0.75, y: outer * 0.75)
            .shadow(color: palette.highlight.opacity(raised), radius: outer, x: -outer * 0.75, y: -outer * 0.75)
    }
}

public extension View {
    /// Puts a soft surface of the given shape and depth behind the view.
    func softSurface<S: Shape>(_ shape: S, depth: CGFloat, elevation: CGFloat = 6) -> some View {
        background(SoftSurface(shape, depth: depth, elevation: elevation))
    }
}
