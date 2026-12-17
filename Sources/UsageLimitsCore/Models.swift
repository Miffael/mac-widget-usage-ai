import Foundation

/// Which rolling window a limit belongs to. Both Claude and Antigravity have these two.
public enum LimitWindowKind: String, Codable, Sendable, CaseIterable {
    case fiveHour
    case weekly
}

/// One limit: how much of it is used and when it resets.
public struct LimitWindow: Codable, Sendable, Equatable {
    public var kind: LimitWindowKind
    /// Extra qualifier when a provider has several limits of the same kind,
    /// e.g. "all models" or "Sonnet only" for Claude's weekly limits.
    public var label: String?
    /// 0...1, already clamped.
    public var usedFraction: Double
    /// nil when the provider does not report a reset time (for example an untouched limit).
    public var resetsAt: Date?

    public init(kind: LimitWindowKind, label: String? = nil, usedFraction: Double, resetsAt: Date? = nil) {
        self.kind = kind
        self.label = label
        self.usedFraction = min(max(usedFraction, 0), 1)
        self.resetsAt = resetsAt
    }
}

/// A set of models that share the same limits (Antigravity has "Gemini Models"
/// and "Claude and GPT models"; Claude has a single group).
public struct LimitGroup: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var windows: [LimitWindow]

    public init(id: String, name: String, windows: [LimitWindow]) {
        self.id = id
        self.name = name
        self.windows = windows
    }

    /// The main window of a kind: the one without a label, or the first one.
    public func window(_ kind: LimitWindowKind) -> LimitWindow? {
        let ofKind = windows.filter { $0.kind == kind }
        return ofKind.first { $0.label == nil } ?? ofKind.first
    }
}

/// Everything one provider reported in one fetch.
public struct ProviderReport: Codable, Sendable, Equatable {
    public var providerID: String
    public var displayName: String
    public var groups: [LimitGroup]
    public var fetchedAt: Date

    public init(providerID: String, displayName: String, groups: [LimitGroup], fetchedAt: Date) {
        self.providerID = providerID
        self.displayName = displayName
        self.groups = groups
        self.fetchedAt = fetchedAt
    }
}

public enum ProviderError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The CLI binary is missing at the expected path.
    case cliNotFound(path: String)
    /// The CLI ran but exited with an error.
    case commandFailed(exitCode: Int32, message: String)
    /// The CLI did not finish in time and was stopped.
    case timedOut(seconds: Double)
    /// The CLI answered, but the answer could not be understood.
    case unexpectedOutput(String)

    public var description: String {
        switch self {
        case .cliNotFound(let path): "CLI not found at \(path)"
        case .commandFailed(let code, let message): "CLI exited with code \(code): \(message)"
        case .timedOut(let seconds): "CLI did not answer within \(Int(seconds)) s"
        case .unexpectedOutput(let detail): "Unexpected CLI output: \(detail)"
        }
    }
}

/// A source of subscription limits.
public protocol UsageProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    func fetch() async throws -> ProviderReport
}
