import SoftKit
import SwiftUI

/// The body of the local-models card: the period switch, three raised tiles
/// (requests, model time, tokens), who sent the requests, and Ollama's state now.
struct LocalModelsCard: View {
    let module: LocalModelsModule

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = SoftPalette(scheme)
        let summary = module.summary(for: module.period)

        VStack(spacing: 12) {
            SoftSegmented(options: LocalPeriod.allCases, selected: module.period, label: LocalText.period) { period in
                module.period = period
            }

            HStack(spacing: 10) {
                StatTile(value: "\(summary.requests)", caption: LocalText.requests(summary.requests), palette: palette)
                StatTile(value: LocalText.duration(milliseconds: summary.totalMilliseconds), caption: "работы", palette: palette)
                StatTile(value: LocalText.count(summary.tokens), caption: "токенов", palette: palette)
            }

            if summary.requests > 0 {
                Text("вход \(LocalText.count(summary.promptTokens)) · выход \(LocalText.count(summary.outputTokens))")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .monospacedDigit()
                ClientSplit(clients: summary.clients, palette: palette)
            } else if module.loadedAt != nil {
                Text("За этот период локальные модели не вызывались")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(statusTint(palette))
                    .frame(width: 6, height: 6)
                Text(statusText(summary))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
    }

    private func statusText(_ summary: LocalUsageSummary) -> String {
        let state = LocalText.ollama(module.ollama)
        guard summary.failures > 0 else { return state }
        return "\(state) · ошибок: \(summary.failures)"
    }

    private func statusTint(_ palette: SoftPalette) -> Color {
        switch module.ollama {
        case .running(let models) where !models.isEmpty: palette.accent
        case .running: palette.secondaryText
        case .unreachable: palette.critical
        case nil: palette.secondaryText.opacity(0.5)
        }
    }
}

/// A raised tile with a big number and a caption under it.
private struct StatTile: View {
    let value: String
    let caption: String
    let palette: SoftPalette

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(palette.text)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .padding(.horizontal, 6)
        .softSurface(RoundedRectangle(cornerRadius: 14, style: .continuous), depth: 1, elevation: 4)
        .accessibilityElement(children: .combine)
    }
}

/// A sunken bar split by who sent the requests, with the names and counts under it.
private struct ClientSplit: View {
    let clients: [LocalUsageSummary.ClientShare]
    let palette: SoftPalette

    var body: some View {
        let total = max(clients.reduce(0) { $0 + $1.requests }, 1)
        VStack(spacing: 5) {
            GeometryReader { proxy in
                let width = proxy.size.width - 6
                HStack(spacing: 2) {
                    ForEach(Array(clients.enumerated()), id: \.element.client) { index, share in
                        Capsule()
                            .fill(tint(index))
                            .frame(width: max(width * CGFloat(share.requests) / CGFloat(total) - 2, 4))
                    }
                    Spacer(minLength: 0)
                }
                .padding(3)
            }
            .frame(height: 12)
            .softSurface(Capsule(), depth: -1, elevation: 3)

            HStack(spacing: 10) {
                ForEach(Array(clients.enumerated()), id: \.element.client) { index, share in
                    HStack(spacing: 4) {
                        Circle().fill(tint(index)).frame(width: 6, height: 6)
                        Text("\(LocalText.client(share.client)) \(share.requests)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func tint(_ index: Int) -> Color {
        palette.accent.opacity([1, 0.5, 0.3][min(index, 2)])
    }
}

/// A chip: an outlined square with pins on each side and an accent core.
struct ChipGlyph: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: origin.x + x * side, y: origin.y + y * side, width: w * side, height: h * side)
            }
            let ink = GraphicsContext.Shading.color(Color(white: 0.5))
            var pins = Path()
            for t in [0.32, 0.5, 0.68] {
                pins.move(to: CGPoint(x: origin.x + t * side, y: origin.y + 0.04 * side))
                pins.addLine(to: CGPoint(x: origin.x + t * side, y: origin.y + 0.96 * side))
                pins.move(to: CGPoint(x: origin.x + 0.04 * side, y: origin.y + t * side))
                pins.addLine(to: CGPoint(x: origin.x + 0.96 * side, y: origin.y + t * side))
            }
            context.stroke(pins, with: ink, style: StrokeStyle(lineWidth: side * 0.08, lineCap: .round))
            let body = Path(roundedRect: rect(0.18, 0.18, 0.64, 0.64), cornerRadius: side * 0.12)
            context.fill(body, with: .color(Color(white: 0.5)))
            let core = Path(roundedRect: rect(0.33, 0.33, 0.34, 0.34), cornerRadius: side * 0.06)
            context.fill(core, with: .color(Color(red: 1.0, green: 0.478, blue: 0.239)))
        }
    }
}
