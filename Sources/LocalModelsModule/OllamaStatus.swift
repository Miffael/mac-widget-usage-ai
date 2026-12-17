import Foundation

/// What the local Ollama server is doing right now (from its `/api/ps`).
public enum OllamaState: Sendable, Equatable {
    /// The server did not answer: Ollama is not running.
    case unreachable
    /// The models now in memory; empty when none is loaded.
    case running([LoadedModel])

    public struct LoadedModel: Sendable, Equatable {
        public var name: String
        public var bytes: Int64

        public init(name: String, bytes: Int64) {
            self.name = name
            self.bytes = bytes
        }
    }

    /// Reads the `/api/ps` answer. Nil when it is not the expected JSON.
    static func parse(_ data: Data) -> OllamaState? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["models"] as? [[String: Any]]
        else { return nil }
        return .running(models.compactMap { model in
            guard let name = model["name"] as? String else { return nil }
            return LoadedModel(name: name, bytes: (model["size"] as? NSNumber)?.int64Value ?? 0)
        })
    }
}

/// Where the local-models module gets its data: the usage journal and Ollama's state.
public protocol LocalModelsSource: Sendable {
    func calls(since: Date, now: Date) async -> [LocalCall]
    func ollamaState() async -> OllamaState
}

/// The real source: the journal files on disk and the Ollama server on this Mac.
public struct LiveLocalModelsSource: LocalModelsSource {
    public let journal: LocalUsageJournal
    public let ollamaURL: URL

    /// `$OLLAMA_HOST`, else http://127.0.0.1:11434 (same rule as the bridges).
    public static var defaultOllamaURL: URL {
        var host = ProcessInfo.processInfo.environment["OLLAMA_HOST"] ?? ""
        if host.isEmpty { host = "http://127.0.0.1:11434" }
        if !host.contains("://") { host = "http://" + host }
        return URL(string: host) ?? URL(string: "http://127.0.0.1:11434")!
    }

    public init(journal: LocalUsageJournal = LocalUsageJournal(), ollamaURL: URL = LiveLocalModelsSource.defaultOllamaURL) {
        self.journal = journal
        self.ollamaURL = ollamaURL
    }

    public func calls(since: Date, now: Date) async -> [LocalCall] {
        let journal = journal
        // File reading happens off the main thread.
        return await Task.detached(priority: .utility) { journal.calls(since: since, now: now) }.value
    }

    public func ollamaState() async -> OllamaState {
        var request = URLRequest(url: ollamaURL.appending(path: "api/ps"))
        request.timeoutInterval = 2
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return .unreachable }
        return OllamaState.parse(data) ?? .unreachable
    }
}
