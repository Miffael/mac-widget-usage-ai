import Foundation
import ModuleKit
import Observation
import SwiftUI

/// A widget module that shows how much work Claude and Antigravity handed to local
/// Ollama models: requests, model time and tokens, from the bridges' usage journal,
/// plus which model is in memory right now.
@MainActor
@Observable
public final class LocalModelsModule: WidgetModule {
    public let id = "local.ollama"
    public let title = "Локальные модели"
    public let refreshInterval: Duration

    /// Calls of the last 7 days (the longest period the card shows).
    public private(set) var calls: [LocalCall] = []
    public private(set) var ollama: OllamaState?
    /// When the data was read; nil before the first refresh.
    public private(set) var loadedAt: Date?
    /// The period the card shows. Kept here, so it survives closing the panel.
    public var period: LocalPeriod = .today

    @ObservationIgnored private let source: any LocalModelsSource

    public init(source: any LocalModelsSource = LiveLocalModelsSource(), refreshInterval: Duration = .seconds(300)) {
        self.source = source
        self.refreshInterval = refreshInterval
    }

    /// The module only informs; it never asks for attention.
    public var level: ModuleLevel {
        loadedAt == nil ? .unknown : .normal
    }

    public func summary(for period: LocalPeriod, now: Date = Date()) -> LocalUsageSummary {
        let start = period.start(now: now)
        return LocalUsageSummary(calls: calls.filter { $0.time >= start })
    }

    public func refresh() async {
        let now = Date()
        async let recent = source.calls(since: LocalPeriod.week.start(now: now), now: now)
        async let state = source.ollamaState()
        calls = await recent
        ollama = await state
        loadedAt = now
    }

    public func makeIcon() -> AnyView {
        AnyView(ChipGlyph())
    }

    public func makeCard() -> AnyView {
        AnyView(LocalModelsCard(module: self))
    }
}
