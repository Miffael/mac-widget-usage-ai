import Foundation

/// The outcome of polling one provider: its report, or why there is none.
/// Used by the console mode `--dump`.
public struct ProviderOutcome: Codable, Sendable {
    public init(providerID: String, displayName: String, report: ProviderReport? = nil, error: String? = nil) {
        self.providerID = providerID
        self.displayName = displayName
        self.report = report
        self.error = error
    }

    public var providerID: String
    public var displayName: String
    public var report: ProviderReport?
    public var error: String?
}
