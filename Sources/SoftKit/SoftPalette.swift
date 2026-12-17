import SwiftUI

/// Colours of the soft UI for one colour scheme.
///
/// Soft UI shows depth only with shadows along the outline of a shape that has the
/// same colour as the background:
/// - shadows falling **outside** the outline (light on one side, dark on the other)
///   make the shape look one level **closer** (raised);
/// - shadows falling **inside** the outline make it look one level **deeper** (sunken).
public struct SoftPalette: Sendable {
    /// The colour of the panel and of every surface on it.
    public var base: Color
    /// The highlight side of a shadow pair (top-left).
    public var highlight: Color
    /// The shade side of a shadow pair (bottom-right).
    public var shade: Color
    public var text: Color
    public var secondaryText: Color
    /// Fill of the usage arc.
    public var accent: Color
    /// Fill of the usage arc when a limit is nearly used up.
    public var critical: Color
    /// Shadow of the whole panel over the desktop.
    public var dropShadow: Color
    /// Halo around the resting drop: a dark shadow in the light theme (so a light drop
    /// shows on a white desktop), an accent-coloured glow in the dark theme.
    public var dropGlow: Color
    public var dropGlowRadius: CGFloat

    public init(_ scheme: ColorScheme) {
        switch scheme {
        case .dark:
            base = Color(red: 0.165, green: 0.176, blue: 0.196)
            highlight = Color(white: 1, opacity: 0.075)
            shade = Color(white: 0, opacity: 0.6)
            text = Color(white: 0.93)
            secondaryText = Color(white: 0.6)
            dropShadow = Color(white: 0, opacity: 0.55)
            dropGlow = Color(red: 1.0, green: 0.478, blue: 0.239, opacity: 0.85)
            dropGlowRadius = 9
        default:
            base = Color(red: 0.898, green: 0.914, blue: 0.910)
            highlight = Color(white: 1, opacity: 0.95)
            shade = Color(red: 0.60, green: 0.65, blue: 0.64, opacity: 0.6)
            text = Color(white: 0.11)
            secondaryText = Color(white: 0.45)
            dropShadow = Color(white: 0, opacity: 0.2)
            dropGlow = Color(white: 0, opacity: 0.45)
            dropGlowRadius = 7
        }
        accent = Color(red: 1.0, green: 0.478, blue: 0.239)
        critical = Color(red: 0.925, green: 0.259, blue: 0.239)
    }
}
