import ModuleKit
import SoftKit
import SwiftUI

/// What the views ask the shell to do. The controller fills these in.
@MainActor
struct ShellActions {
    var toggleTheme: () -> Void = {}
    var showPage: (ShellModel.Page) -> Void = { _ in }
    var setIntervalMinutes: (Int) -> Void = { _ in }
    var moveModule: (_ id: String, _ offset: Int) -> Void = { _, _ in }
    var setModuleHidden: (_ id: String, _ hidden: Bool) -> Void = { _, _ in }
    var setLaunchAtLogin: (Bool) -> Void = { _ in }
}

/// The settings page of the panel: refresh interval, which modules show and in
/// what order, and launch at login. Each setting sits on a raised card.
struct SettingsPage: View {
    let host: ModuleHost
    let loginItem: LoginItemState
    let actions: ShellActions

    static let intervalChoices = [2, 5, 10, 30]
    /// Shown as selected when the user has not chosen an interval (the modules' own 5 minutes).
    static let defaultIntervalMinutes = 5

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = SoftPalette(scheme)
        VStack(spacing: 14) {
            section(title: "Обновлять каждые", palette: palette) {
                SoftSegmented(options: Self.intervalChoices, selected: currentInterval,
                              label: { "\($0) мин" }, onSelect: actions.setIntervalMinutes)
            }

            section(title: "Модули", palette: palette) {
                VStack(spacing: 10) {
                    let modules = host.orderedModules
                    ForEach(Array(modules.enumerated()), id: \.element.id) { index, module in
                        moduleRow(module, isFirst: index == 0, isLast: index == modules.count - 1, palette: palette)
                    }
                }
            }

            section(title: nil, palette: palette) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Запускать при входе")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.text)
                        Spacer()
                        SoftToggle(isOn: loginItem.enabled, isEnabled: loginItem.available,
                                   onChange: actions.setLaunchAtLogin)
                    }
                    if let note = loginNote {
                        Text(note)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var currentInterval: Int {
        guard let interval = host.intervalOverride else { return Self.defaultIntervalMinutes }
        return Int(interval.components.seconds / 60)
    }

    private var loginNote: String? {
        if !loginItem.available { return "Работает, когда приложение запущено из MacWidget.app." }
        if loginItem.needsApproval { return "Разрешите в Системных настройках → Основные → Объекты входа." }
        return nil
    }

    private func moduleRow(_ module: any WidgetModule, isFirst: Bool, isLast: Bool, palette: SoftPalette) -> some View {
        let visible = !host.hidden.contains(module.id)
        return HStack(spacing: 10) {
            module.makeIcon()
                .frame(width: 15, height: 15)
                .frame(width: 28, height: 28)
                .softSurface(Circle(), depth: 1, elevation: 3)
            Text(module.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(visible ? palette.text : palette.secondaryText)
            Spacer(minLength: 4)
            orderButton("chevron.up", enabled: !isFirst) { actions.moveModule(module.id, -1) }
            orderButton("chevron.down", enabled: !isLast) { actions.moveModule(module.id, 1) }
            SoftToggle(isOn: visible) { actions.setModuleHidden(module.id, !$0) }
                .accessibilityLabel("Показывать \(module.title)")
        }
    }

    private func orderButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        SoftIconButton(systemName: symbol, size: 24) {
            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { action() }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(symbol == "chevron.up" ? "Выше" : "Ниже")
    }

    private func section(title: String?, palette: SoftPalette, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softSurface(RoundedRectangle(cornerRadius: 22, style: .continuous), depth: 1, elevation: 6)
    }
}
