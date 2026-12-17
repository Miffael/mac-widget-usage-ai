import Foundation
import ServiceManagement

/// What the "launch at login" switch shows.
struct LoginItemState: Equatable {
    /// False when the app does not run from an `.app` bundle (for example
    /// `.build/release/MacWidget`): macOS registers only bundled apps.
    var available: Bool
    var enabled: Bool
    /// The user has to allow the app in System Settings → General → Login Items.
    var needsApproval: Bool

    static let unavailable = LoginItemState(available: false, enabled: false, needsApproval: false)
}

/// Starts the app when the user logs in, through `SMAppService.mainApp`.
/// macOS keeps this setting itself, so the app stores nothing.
@MainActor
enum LoginItem {
    static var isBundledApp: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static func state() -> LoginItemState {
        guard isBundledApp else { return .unavailable }
        switch SMAppService.mainApp.status {
        case .enabled: return LoginItemState(available: true, enabled: true, needsApproval: false)
        case .requiresApproval: return LoginItemState(available: true, enabled: true, needsApproval: true)
        default: return LoginItemState(available: true, enabled: false, needsApproval: false)
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard isBundledApp else { return }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
