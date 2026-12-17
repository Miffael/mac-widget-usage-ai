import ModuleKit
import Observation
import SoftKit
import SwiftUI

/// Light or dark look of the shell and every module in it.
public enum ShellTheme: String, Codable, Sendable {
    case light, dark

    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
    var toggled: ShellTheme { self == .dark ? .light : .dark }
}

/// What the shell shows right now. The controller changes it; the views draw it.
@MainActor
@Observable
final class ShellModel {
    enum Mode {
        /// The drop on the edge.
        case collapsed
        /// The drop follows the pointer as a round blob.
        case dragging
        /// The panel is open or opening.
        case open
        /// The panel is flowing back into the drop.
        case closing
    }

    /// What the open panel shows.
    enum Page {
        case modules
        case settings
    }

    var mode: Mode = .collapsed
    var edge: ScreenEdge
    var theme: ShellTheme
    /// 0 = drop, 1 = panel. Animated by the controller.
    var progress: CGFloat = 0
    /// The drop and the panel in the window's view coordinates.
    var dropRect: CGRect = .zero
    var panelRect: CGRect = .zero
    /// The module cards fade in after the liquid has filled the panel.
    var contentVisible = false
    /// The cards scroll when the panel is capped by the screen height. Off in PNG
    /// snapshots: ImageRenderer does not draw the content of a ScrollView.
    var contentScrolls = true
    var page: Page = .modules
    var loginItem: LoginItemState = .unavailable
    let host: ModuleHost
    @ObservationIgnored var actions = ShellActions()

    init(host: ModuleHost, edge: ScreenEdge, theme: ShellTheme) {
        self.host = host
        self.edge = edge
        self.theme = theme
    }
}

/// Sizes of the shell, in points.
enum ShellMetrics {
    static let dropAlong: CGFloat = 76
    static let dropDepth: CGFloat = 24
    static let dragDiameter: CGFloat = 40
    /// Transparent room around the shape for its shadow and the liquid motion.
    static let margin: CGFloat = 18
    static let panelWidth: CGFloat = 340
    static let panelShoulder: CGFloat = 12
    static let panelCornerRadius: CGFloat = 28
    static let panelPadding: CGFloat = 16
    /// The header row of the open panel: its height and the width of its buttons
    /// (settings and theme, 30 pt each, 10 pt apart).
    static let headerHeight: CGFloat = 30
    static let headerButtonsWidth: CGFloat = 70
}

extension ModuleLevel {
    var tint: Color {
        switch self {
        case .unknown: .gray
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
}

/// The content of the shell window.
struct ShellRootView: View {
    let model: ShellModel
    /// Only for PNG snapshots: draw the resting drop in SwiftUI (no Core Animation layer there).
    var drawsRestingBody = false

    var body: some View {
        let palette = SoftPalette(model.theme.colorScheme)

        ZStack(alignment: .topLeading) {
            if model.mode == .dragging {
                Circle()
                    .fill(palette.base)
                    .overlay(Circle().fill(model.host.level.tint).frame(width: 7, height: 7).shadow(color: model.host.level.tint, radius: 3))
                    .shadow(color: palette.dropGlow, radius: palette.dropGlowRadius)
                    .padding(ShellMetrics.margin)
                    .transition(.scale(scale: 2.2).combined(with: .opacity))
            } else {
                LiquidSilhouette(
                    edge: model.edge,
                    dropRect: model.dropRect,
                    panelRect: model.panelRect,
                    progress: model.progress,
                    // The Core Animation drop is hidden while the shell is open or closing.
                    drawsRestingBody: drawsRestingBody || model.mode != .collapsed,
                    fill: palette.base,
                    levelTint: model.host.level.tint,
                    dropGlow: palette.dropGlow,
                    dropGlowRadius: palette.dropGlowRadius,
                    panelShadow: palette.dropShadow
                )

                if model.mode == .open || model.mode == .closing {
                    PanelContent(host: model.host, theme: model.theme, page: model.page,
                                 loginItem: model.loginItem, actions: model.actions, scrollable: model.contentScrolls)
                        .padding(PanelContent.insets(for: model.edge))
                        .frame(width: model.panelRect.width, height: model.panelRect.height, alignment: .top)
                        // While the panel grows or shrinks between pages, nothing spills out of the liquid.
                        .clipShape(EdgeShape(edge: model.edge, shoulder: ShellMetrics.panelShoulder,
                                             cornerRadius: ShellMetrics.panelCornerRadius))
                        .offset(x: model.panelRect.minX, y: model.panelRect.minY)
                        .opacity(model.contentVisible ? 1 : 0)
                        .scaleEffect(model.contentVisible ? 1 : 0.97)
                        // Rings fill up from empty each time the panel opens.
                        .environment(\.softReveal, model.contentVisible ? 1 : 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, model.theme.colorScheme)
    }
}

/// The inside of the open panel: the header buttons, then the module cards or the settings.
struct PanelContent: View {
    let host: ModuleHost
    let theme: ShellTheme
    let page: ShellModel.Page
    let loginItem: LoginItemState
    let actions: ShellActions
    /// True in the open panel: the cards scroll under the header when the panel is
    /// capped by the screen height. False when the natural height is measured.
    var scrollable = false

    @Environment(\.colorScheme) private var scheme

    /// Room around the scrolled content, so the cards' soft shadows are not cut off
    /// by the edge of the scroll view.
    static let shadowRoom: CGFloat = 12

    /// Padding inside the panel shape. The shoulders run along the edge, so the
    /// sides along the edge get extra room.
    static func insets(for edge: ScreenEdge) -> EdgeInsets {
        let p = ShellMetrics.panelPadding
        let s = ShellMetrics.panelShoulder
        return edge.runsHorizontally
            ? EdgeInsets(top: p, leading: p + s, bottom: p, trailing: p + s)
            : EdgeInsets(top: p + s, leading: p, bottom: p + s, trailing: p)
    }

    var body: some View {
        let palette = SoftPalette(scheme)
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                if page == .settings {
                    Text("Настройки")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(palette.text)
                        .padding(.leading, 4)
                        .transition(.opacity)
                }
                Spacer()
                SoftIconButton(systemName: page == .settings ? "checkmark" : "gearshape.fill", size: 30) {
                    actions.showPage(page == .settings ? .modules : .settings)
                }
                .accessibilityLabel(page == .settings ? "Готово" : "Настройки")
                SoftIconButton(systemName: theme == .dark ? "sun.max.fill" : "moon.fill", size: 30, action: actions.toggleTheme)
                    .accessibilityLabel(theme == .dark ? "Светлая тема" : "Тёмная тема")
            }

            scrolling(ZStack(alignment: .top) {
                switch page {
                case .modules:
                    VStack(spacing: 16) {
                        let modules = host.visibleModules
                        if modules.isEmpty {
                            Text("Все модули скрыты. Включите их в настройках.")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.secondaryText)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 24)
                        }
                        ForEach(modules, id: \.id) { module in
                            ModuleCard(module: module)
                        }
                    }
                    .transition(.opacity)
                case .settings:
                    SettingsPage(host: host, loginItem: loginItem, actions: actions)
                        .transition(.opacity)
                }
            })
        }
    }

    @ViewBuilder
    private func scrolling(_ content: some View) -> some View {
        if scrollable {
            ScrollView(.vertical, showsIndicators: false) {
                content.padding(Self.shadowRoom)
            }
            // A new panel starts at the first card, even while the cards are still growing.
            .defaultScrollAnchor(.top)
            // Cards fade out at the top and bottom of the scroll area instead of being cut.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.shadowRoom)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.shadowRoom)
                }
            }
            .padding(-Self.shadowRoom)
        } else {
            content
        }
    }
}

/// A raised card: the module's icon and title, then the module's own content.
struct ModuleCard: View {
    let module: any WidgetModule

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = SoftPalette(scheme)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                module.makeIcon()
                    .frame(width: 17, height: 17)
                    .frame(width: 32, height: 32)
                    .softSurface(Circle(), depth: 1, elevation: 4)
                Text(module.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.text)
                Spacer()
            }
            module.makeCard()
        }
        .padding(16)
        .softSurface(RoundedRectangle(cornerRadius: 26, style: .continuous), depth: 1, elevation: 8)
    }
}
