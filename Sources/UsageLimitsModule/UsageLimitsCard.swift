import SoftKit
import SwiftUI
import UsageLimitsCore

/// The body of a usage module's card: one ring per model group showing how much of
/// the selected limit is used, and the switch between the 5-hour and weekly limits.
struct UsageLimitsCard: View {
    let module: UsageLimitsModule

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = SoftPalette(scheme)
        let kind = module.selectedKind

        VStack(spacing: 14) {
            if let report = module.report {
                let side: CGFloat = report.groups.count > 1 ? 104 : 120
                HStack(alignment: .top, spacing: 20) {
                    ForEach(report.groups) { group in
                        VStack(spacing: 6) {
                            let window = group.window(kind)
                            SoftRing(value: window?.usedFraction ?? 0, tint: tint(for: window, palette: palette)) {
                                RingLabel(window: window, side: side, palette: palette)
                            }
                            .frame(width: side, height: side)

                            if report.groups.count > 1 {
                                Text(LimitText.shortGroupName(group.name))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(palette.secondaryText)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                LimitSwitch(
                    selected: kind,
                    select: { newKind in
                        withAnimation(.spring(duration: 0.55, bounce: 0.22)) { module.selectedKind = newKind }
                    },
                    detail: { kind, now in
                        LimitText.reset(LimitText.mainWindow(report, kind: kind)?.resetsAt, now: now)
                    }
                )
            } else if module.lastError == nil {
                Text("Загружаю…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }

            if let error = module.lastError {
                Text(statusLine(error: error))
                    .font(.system(size: 10.5))
                    .foregroundStyle(module.report == nil ? palette.critical : palette.secondaryText)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func tint(for window: LimitWindow?, palette: SoftPalette) -> Color {
        (window?.usedFraction ?? 0) >= UsageLimitsModule.criticalThreshold ? palette.critical : palette.accent
    }

    private func statusLine(error: String) -> String {
        guard let report = module.report else { return "Нет данных: \(error)" }
        let time = report.fetchedAt.formatted(date: .omitted, time: .shortened)
        return "Не удалось обновить, показаны данные от \(time)"
    }
}

/// The number on the raised disc in the middle of the ring.
private struct RingLabel: View {
    let window: LimitWindow?
    let side: CGFloat
    let palette: SoftPalette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            if let window {
                Text("\(LimitText.percent(window.usedFraction))")
                    .font(.system(size: side * 0.2, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("%")
                    .font(.system(size: side * 0.1, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
            } else {
                Text("—").font(.system(size: side * 0.18, weight: .semibold))
            }
        }
        .foregroundStyle(palette.text)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
    }
}
