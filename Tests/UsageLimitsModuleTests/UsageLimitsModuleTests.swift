import Foundation
import ModuleKit
import Testing
import UsageLimitsCore
@testable import UsageLimitsModule

/// A provider that returns whatever the test sets, and counts calls.
final class FakeProvider: UsageProvider, @unchecked Sendable {
    let id: String
    let displayName: String
    private let lock = NSLock()
    private var _next: Result<[Double], ProviderError>
    private var _calls = 0

    init(id: String = "fake", used: [Double]) {
        self.id = id
        self.displayName = id.capitalized
        self._next = .success(used)
    }

    var calls: Int { lock.withLock { _calls } }

    func fail(_ error: ProviderError) { lock.withLock { _next = .failure(error) } }

    func fetch() async throws -> ProviderReport {
        let next = lock.withLock { () -> Result<[Double], ProviderError> in
            _calls += 1
            return _next
        }
        let windows = try next.get().map { LimitWindow(kind: .weekly, usedFraction: $0) }
        return ProviderReport(providerID: id, displayName: displayName,
                              groups: [LimitGroup(id: id, name: displayName, windows: windows)], fetchedAt: Date())
    }
}

@MainActor
@Suite struct UsageLimitsModuleTests {
    @Test func levelIsUnknownBeforeFirstRefresh() {
        let module = UsageLimitsModule(provider: FakeProvider(used: [0.1]))
        #expect(module.level == .unknown)
        #expect(module.id == "usage.fake")
    }

    @Test(arguments: [
        ([0.1, 0.5], ModuleLevel.normal),
        ([0.1, 0.75], ModuleLevel.warning),
        ([0.95, 0.2], ModuleLevel.critical),
    ])
    func levelFollowsHighestWindow(used: [Double], expected: ModuleLevel) async {
        let module = UsageLimitsModule(provider: FakeProvider(used: used))
        await module.refresh()
        #expect(module.level == expected)
    }

    @Test func failedRefreshKeepsLastReport() async {
        let provider = FakeProvider(used: [0.4])
        let module = UsageLimitsModule(provider: provider)
        await module.refresh()
        provider.fail(.timedOut(seconds: 30))
        await module.refresh()

        #expect(module.report != nil, "old numbers stay, marked stale by the card")
        #expect(module.lastError != nil)
        #expect(module.level == .normal)
    }

    @Test func hostShowsHighestLevelAndDropsDuplicateIDs() async {
        let calm = UsageLimitsModule(provider: FakeProvider(id: "a", used: [0.2]))
        let hot = UsageLimitsModule(provider: FakeProvider(id: "b", used: [0.92]))
        let duplicate = UsageLimitsModule(provider: FakeProvider(id: "a", used: [0.99]))
        let host = ModuleHost(modules: [calm, hot, duplicate])

        #expect(host.modules.count == 2)
        #expect(host.level == .unknown)
        await host.refreshAll()
        #expect(host.level == .critical)
    }

    @Test func refreshStaleSkipsFreshModules() async {
        let provider = FakeProvider(used: [0.2])
        let host = ModuleHost(modules: [UsageLimitsModule(provider: provider)])

        await host.refreshStale(maxAge: .seconds(60))
        await host.refreshStale(maxAge: .seconds(60))
        #expect(provider.calls == 1)

        await host.refreshStale(maxAge: .zero)
        #expect(provider.calls == 2)
    }
}
