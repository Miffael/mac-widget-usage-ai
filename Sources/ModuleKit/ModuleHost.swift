import Foundation
import Observation

/// Holds the registered modules and refreshes each one on its own schedule.
/// The shell UI reads `visibleModules` and `level`; it never talks to a data source.
///
/// Refreshes run one at a time. A module's refresh may start a heavy command-line
/// tool (about 250 MB each), so two of them never run together.
///
/// The user can reorder modules, hide some, and override how often they refresh.
/// Hidden modules are not refreshed and do not count for the drop's level.
@MainActor
@Observable
public final class ModuleHost {
    /// Every registered module, in registration order.
    public private(set) var modules: [any WidgetModule]
    /// Module ids in the order the user chose. Modules missing here follow, in
    /// registration order (for example a module added in a newer version).
    public private(set) var order: [String] = []
    /// Ids of modules the user switched off.
    public private(set) var hidden: Set<String> = []
    /// Refresh interval chosen by the user for every module; nil = each module's own.
    public private(set) var intervalOverride: Duration?

    @ObservationIgnored private var loops: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastRefresh: [String: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var running = false
    /// The last refresh in the queue. Each new refresh waits for it to finish.
    @ObservationIgnored private var queueTail: Task<Void, Never>?
    /// Refreshes queued or running, by module id, so a module is never queued twice.
    @ObservationIgnored private var pending: [String: Task<Void, Never>] = [:]

    public init(modules: [any WidgetModule]) {
        var seen = Set<String>()
        self.modules = modules.filter { seen.insert($0.id).inserted }
    }

    /// The modules the panel shows, in the user's order.
    public var visibleModules: [any WidgetModule] {
        orderedModules.filter { !hidden.contains($0.id) }
    }

    /// Every module in the user's order, hidden ones included (for settings).
    public var orderedModules: [any WidgetModule] {
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return modules.enumerated()
            .sorted { lhs, rhs in
                let left = rank[lhs.element.id] ?? order.count + lhs.offset
                let right = rank[rhs.element.id] ?? order.count + rhs.offset
                return left < right
            }
            .map(\.element)
    }

    /// The level the collapsed drop shows: the highest among the visible modules.
    public var level: ModuleLevel {
        visibleModules.map(\.level).max() ?? .unknown
    }

    public func module(id: String) -> (any WidgetModule)? {
        modules.first { $0.id == id }
    }

    public func interval(for module: any WidgetModule) -> Duration {
        intervalOverride ?? module.refreshInterval
    }

    // MARK: Settings

    /// Apply saved settings. Unknown ids are kept in `order` harmlessly and ignored.
    public func configure(order: [String]? = nil, hidden: Set<String>? = nil, interval: Duration?? = nil) {
        if let order { self.order = order }
        if let hidden { self.hidden = hidden }
        if let interval { intervalOverride = interval }
        restartIfRunning()
    }

    public func setHidden(_ isHidden: Bool, id: String) {
        if isHidden { hidden.insert(id) } else { hidden.remove(id) }
        restartIfRunning()
    }

    /// Move a module one place up (-1) or down (+1) in the user's order.
    public func move(id: String, by offset: Int) {
        var ids = orderedModules.map(\.id)
        guard let index = ids.firstIndex(of: id) else { return }
        let target = min(max(index + offset, 0), ids.count - 1)
        guard target != index else { return }
        ids.swapAt(index, target)
        order = ids
    }

    public func setInterval(_ interval: Duration?) {
        intervalOverride = interval
        restartIfRunning()
    }

    // MARK: Refreshing

    /// Refresh every visible module now, one after another in the panel's order.
    public func refreshAll() async {
        for module in visibleModules {
            await refresh(module)
        }
    }

    /// Refresh only the visible modules whose data is older than `maxAge`
    /// (used when the panel opens, so it does not show stale numbers).
    public func refreshStale(maxAge: Duration) async {
        let now = ContinuousClock.now
        for module in visibleModules where lastRefresh[module.id].map({ now - $0 > maxAge }) ?? true {
            await refresh(module)
        }
    }

    /// Start one refresh loop per visible module. Calling it again does nothing new.
    public func start() {
        running = true
        for module in visibleModules where loops[module.id] == nil {
            loops[module.id] = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    // A module refreshed recently (e.g. just before a restart) waits out its interval first.
                    let interval = self.interval(for: module)
                    if let last = self.lastRefresh[module.id], ContinuousClock.now - last < interval {
                        try? await Task.sleep(for: interval - (ContinuousClock.now - last))
                        continue
                    }
                    await self.refresh(module)
                    try? await Task.sleep(for: interval)
                }
            }
        }
    }

    public func stop() {
        running = false
        loops.values.forEach { $0.cancel() }
        loops.removeAll()
    }

    private func restartIfRunning() {
        guard running else { return }
        stop()
        start()
    }

    /// Put a refresh of `module` at the end of the queue and wait for it.
    /// If that module is already queued or running, wait for that refresh instead.
    private func refresh(_ module: any WidgetModule) async {
        if let queued = pending[module.id] {
            await queued.value
            return
        }
        let previous = queueTail
        let id = module.id
        let task = Task { [weak self] in
            await previous?.value
            await module.refresh()
            guard let self else { return }
            self.lastRefresh[id] = .now
            self.pending[id] = nil
        }
        pending[id] = task
        queueTail = task
        await task.value
    }
}
