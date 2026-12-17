import SwiftUI

// Note: this machine builds with Command Line Tools only, where SwiftUI's `@State`
// and `@Entry` macros have no compiler plugin. SoftKit therefore keeps no view-local
// state: values come from the caller, the environment, or a ButtonStyle.

private struct SoftRevealKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

public extension EnvironmentValues {
    /// 0...1: how far rings are filled relative to their value. The container sets it
    /// to 0 while hidden and animates it to 1 when shown, so rings fill up on appear.
    var softReveal: CGFloat {
        get { self[SoftRevealKey.self] }
        set { self[SoftRevealKey.self] = newValue }
    }
}

/// A usage gauge in soft UI: a sunken round well, an arc that fills clockwise from
/// the top as `value` grows (0...1), and a raised disc in the middle that holds the
/// label. The arc animates when the value changes and when the ring is revealed.
public struct SoftRing<Label: View>: View {
    public var value: Double
    public var tint: Color
    public var lineWidth: CGFloat
    private let label: Label

    @Environment(\.softReveal) private var reveal

    public init(value: Double, tint: Color, lineWidth: CGFloat = 9, @ViewBuilder label: () -> Label) {
        self.value = value
        self.tint = tint
        self.lineWidth = lineWidth
        self.label = label()
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let wellInset = side * 0.06
            let arcInset = wellInset + lineWidth * 0.5 + side * 0.035
            let discInset = arcInset + lineWidth * 0.5 + side * 0.07
            let shown = min(max(value, 0), 1) * Double(reveal)

            ZStack {
                SoftSurface(Circle(), depth: -1, elevation: side * 0.05)
                    .padding(wellInset)

                Circle()
                    .trim(from: 0, to: max(0.0001, shown))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.45), radius: 3)
                    .padding(arcInset)
                    .opacity(shown > 0.002 ? 1 : 0)
                    .animation(.spring(duration: 0.8, bounce: 0.15), value: shown)

                SoftSurface(Circle(), depth: 1, elevation: side * 0.04)
                    .padding(discInset)

                label
                    .padding(discInset)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// A soft button: raised at rest, pressed into the surface while held.
public struct SoftButtonStyle<S: Shape>: ButtonStyle {
    let shape: S
    let elevation: CGFloat

    public init(shape: S, elevation: CGFloat = 4) {
        self.shape = shape
        self.elevation = elevation
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .softSurface(shape, depth: configuration.isPressed ? -0.6 : 1, elevation: elevation)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A round raised button with an SF Symbol (vector) on it.
public struct SoftIconButton: View {
    let systemName: String
    let size: CGFloat
    let action: () -> Void

    public init(systemName: String, size: CGFloat = 32, action: @escaping () -> Void) {
        self.systemName = systemName
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), elevation: size * 0.14))
    }
}
