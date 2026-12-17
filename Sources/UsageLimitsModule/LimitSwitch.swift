import SoftKit
import SwiftUI
import UsageLimitsCore

/// The limit switch: a sunken bar with a raised round button inside it.
///
/// The bar (flat, so it reads as the bottom of the sunken track) names the selected
/// limit and when it resets. The round button holds the other limit. Tapping the
/// button swaps them in one motion: the bar shrinks into a round button and rises,
/// while the button stretches into the bar and sinks. "5 hours" always sits on the
/// left and "week" on the right, so the motion goes in both directions.
/// The whole bar is one button: a tap anywhere on it switches to the other limit.
struct LimitSwitch: View {
    let selected: LimitWindowKind
    let select: (LimitWindowKind) -> Void
    /// When the limit resets, shown under "сброс", e.g. "через 3 ч 12 мин".
    let detail: (LimitWindowKind, Date) -> String

    static let height: CGFloat = 42
    static let padding: CGFloat = 5

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: Self.padding) {
            segment(.fiveHour)
            segment(.weekly)
        }
        .padding(Self.padding)
        .softSurface(Capsule(), depth: -1, elevation: 5)
        .contentShape(Capsule())
        .onTapGesture { select(other) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Лимит: \(LimitText.title(selected))")
        .accessibilityHint("Переключить на \(LimitText.title(other))")
    }

    private var other: LimitWindowKind { selected == .fiveHour ? .weekly : .fiveHour }

    private func segment(_ kind: LimitWindowKind) -> some View {
        let palette = SoftPalette(scheme)
        let isSelected = kind == selected

        return ZStack {
            // Bar content: which limit and when it resets.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Лимит")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                        Text(LimitText.title(kind))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(palette.text)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("сброс")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                        Text(detail(kind, context.date))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, 14)
                .frame(minWidth: 0, maxWidth: .infinity)
            }
            .opacity(isSelected ? 1 : 0)

            // Button content: the other limit, short.
            Text(LimitText.short(kind))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.text)
                .fixedSize()
                .opacity(isSelected ? 0 : 1)
        }
        .frame(height: Self.height)
        .frame(width: isSelected ? nil : Self.height)
        .frame(maxWidth: isSelected ? .infinity : Self.height)
        .mask(Capsule())
        .softSurface(Capsule(), depth: isSelected ? 0 : 1, elevation: 4)
    }
}
