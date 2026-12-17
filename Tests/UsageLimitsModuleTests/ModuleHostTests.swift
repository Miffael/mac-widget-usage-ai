import Foundation
import ModuleKit
import Testing
import UsageLimitsCore
@testable import UsageLimitsModule

/// A provider that takes a while to answer and records how many fetches overlap.
final class SlowProvider: UsageProvider, @unchecked Sendable {
    /// Shared by every SlowProvider of one test, like the real CLIs share the machine's memory.
    final class Meter: @unchecked Sendable {
        private let lock = NSLock()
        private var running = 0
        private var _peak = 0
        private var _log: [String] = []
        var peak: Int { lock.withLock { _peak } }
        var log: [String] { lock.withLock { _log } }
        func begin(_ id: String) { lock.withLock { running += 1; _peak = max(_peak, running); _log.append(id) } }
        func end() { lock.withLock { running -= 1 } }
    }

    let id: String
    let displayName: String
    private let meter: Meter

    init(id: String, meter: Meter) {
        self.id = id
        self.displayName = id
        self.meter = meter
    }

    func fetch() async throws -> ProviderReport {
        meter.begin(id)
        defer { meter.end() }
        try? await Task.sleep(for: .milliseconds(40))
        return ProviderReport(providerID: id, displayName: id,
                              groups: [LimitGroup(id: id, name: id, windows: [LimitWindow(kind: .weekly, usedFraction: 0.3)])],
                              fetchedAt: Date())
    }
}

@MainActor
@Suite struct ModuleHostTests {
    private func makeHost() -> (ModuleHost, [FakeProvider]) {
        let providers = [FakeProvider(id: "a", used: [0.95]), FakeProvider(id: "b", used: [0.1]), FakeProvider(id: "c", used: [0.5])]
        return (ModuleHost(modules: providers.map { UsageLimitsModule(provider: $0) }), providers)
    }

    @Test func savedOrderComesFirstAndNewModulesFollow() {
        let (host, _) = makeHost()
        host.configure(order: ["usage.c", "usage.a"])
        #expect(host.orderedModules.map(\.id) == ["usage.c", "usage.a", "usage.b"])
    }

    @Test func moveSwapsNeighboursAndStopsAtTheEnds() {
        let (host, _) = makeHost()
        host.move(id: "usage.b", by: -1)
        #expect(host.orderedModules.map(\.id) == ["usage.b", "usage.a", "usage.c"])
        host.move(id: "usage.b", by: -1)
        #expect(host.orderedModules.map(\.id) == ["usage.b", "usage.a", "usage.c"])
    }

    @Test func hiddenModulesAreNotShownRefreshedOrCounted() async {
        let (host, providers) = makeHost()
        host.setHidden(true, id: "usage.a")
        #expect(host.visibleModules.map(\.id) == ["usage.b", "usage.c"])
        await host.refreshAll()
        #expect(providers[0].calls == 0)
        #expect(providers[1].calls == 1)
        // "a" is at 95% but hidden, so the drop shows the highest visible level.
        #expect(host.level == .normal)
    }

    @Test func intervalOverrideAppliesToEveryModule() {
        let (host, _) = makeHost()
        let module = host.modules[0]
        #expect(host.interval(for: module) == module.refreshInterval)
        host.setInterval(.seconds(120))
        #expect(host.interval(for: module) == .seconds(120))
    }

    @Test func refreshesRunOneAtATime() async {
        let meter = SlowProvider.Meter()
        let host = ModuleHost(modules: ["a", "b", "c"].map { UsageLimitsModule(provider: SlowProvider(id: $0, meter: meter)) })

        // Three callers at once: the panel opening, a timer and a manual refresh.
        async let first: Void = host.refreshAll()
        async let second: Void = host.refreshStale(maxAge: .zero)
        async let third: Void = host.refreshAll()
        _ = await (first, second, third)

        #expect(meter.peak == 1, "no two command-line tools may run together")
        #expect(meter.log == ["a", "b", "c"], "a module already in the queue is not queued again")
    }

    @Test func startedLoopsTakeTurns() async throws {
        let meter = SlowProvider.Meter()
        let host = ModuleHost(modules: ["a", "b"].map { UsageLimitsModule(provider: SlowProvider(id: $0, meter: meter)) })
        host.start()
        try await Task.sleep(for: .milliseconds(200))
        host.stop()

        #expect(meter.log.sorted() == ["a", "b"])
        #expect(meter.peak == 1)
    }
}
