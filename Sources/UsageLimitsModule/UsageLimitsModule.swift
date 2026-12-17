import Foundation
import ModuleKit
import Observation
import SwiftUI
import UsageLimitsCore

/// A widget module that shows the subscription limits of one provider.
/// Claude and Antigravity are two instances of this module with different providers.
@MainActor
@Observable
public final class UsageLimitsModule: WidgetModule {
    public let id: String
    public let title: String
    public let glyph: UsageGlyph
    public let refreshInterval: Duration

    /// The last report that was read successfully. Kept when a later refresh fails,
    /// so the card can show old numbers marked as stale instead of nothing.
    public private(set) var report: ProviderReport?
    /// Why the last refresh failed; nil after a successful one.
    public private(set) var lastError: String?
    public private(set) var isRefreshing = false
    /// The limit the card shows: the 5-hour or the weekly one. Kept here (not in the
    /// view), so the choice survives closing and reopening the panel.
    public var selectedKind: LimitWindowKind = .fiveHour

    /// Used share at which the module asks for attention.
    public static let warningThreshold = 0.75
    public static let criticalThreshold = 0.90

    @ObservationIgnored private let provider: any UsageProvider

    public init(provider: any UsageProvider, glyph: UsageGlyph = .generic, refreshInterval: Duration = .seconds(300)) {
        self.provider = provider
        self.id = "usage.\(provider.id)"
        self.title = provider.displayName
        self.glyph = glyph
        self.refreshInterval = refreshInterval
    }

    public var level: ModuleLevel {
        guard let report else { return .unknown }
        let highest = report.groups.flatMap(\.windows).map(\.usedFraction).max() ?? 0
        if highest >= Self.criticalThreshold { return .critical }
        if highest >= Self.warningThreshold { return .warning }
        return .normal
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            report = try await provider.fetch()
            lastError = nil
        } catch {
            lastError = String(describing: error)
        }
    }

    public func makeIcon() -> AnyView {
        AnyView(UsageGlyphView(glyph: glyph))
    }

    public func makeCard() -> AnyView {
        AnyView(UsageLimitsCard(module: self))
    }
}

public extension UsageLimitsModule {
    static func claude() -> UsageLimitsModule {
        UsageLimitsModule(provider: ClaudeProvider(), glyph: .claude)
    }

    static func antigravity() -> UsageLimitsModule {
        UsageLimitsModule(provider: AntigravityProvider(), glyph: .antigravity)
    }
}
