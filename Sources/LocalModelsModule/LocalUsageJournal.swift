import Foundation

/// One call to a local model, as the Ollama bridges write it to the usage journal.
///
/// The bridges are `~/projects/local-llm/local-ollama` (used by Claude) and
/// `~/projects/local-llm/ollama_mcp.py` (used by Antigravity). Each appends one JSON
/// line per call to `usage-YYYY-MM.jsonl` (UTC month). Only numbers and names are
/// written, never the prompt or the answer.
public struct LocalCall: Sendable, Equatable {
    public var time: Date
    /// Who asked: "claude", "antigravity", …
    public var client: String
    /// Which bridge tool: "ask", "extract", "translate", "image".
    public var tool: String
    public var model: String
    public var promptTokens: Int
    public var outputTokens: Int
    /// Time the model worked on the call, loading included.
    public var totalMilliseconds: Int
    public var ok: Bool

    public init(time: Date, client: String, tool: String = "ask", model: String, promptTokens: Int,
                outputTokens: Int, totalMilliseconds: Int, ok: Bool = true) {
        self.time = time
        self.client = client
        self.tool = tool
        self.model = model
        self.promptTokens = promptTokens
        self.outputTokens = outputTokens
        self.totalMilliseconds = totalMilliseconds
        self.ok = ok
    }
}

/// Reads the usage journal written by the Ollama bridges.
public struct LocalUsageJournal: Sendable {
    public let directory: URL

    /// `$LOCAL_LLM_USAGE_DIR`, else `~/.local/state/local-llm` (same rule as the bridges).
    public static var defaultDirectory: URL {
        if let custom = ProcessInfo.processInfo.environment["LOCAL_LLM_USAGE_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".local/state/local-llm", directoryHint: .isDirectory)
    }

    public init(directory: URL = LocalUsageJournal.defaultDirectory) {
        self.directory = directory
    }

    /// The month files that can hold calls made from `since` to `now`.
    public func files(since: Date, now: Date) -> [URL] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard var month = calendar.dateInterval(of: .month, for: since)?.start else { return [] }
        var urls: [URL] = []
        while month <= now {
            let parts = calendar.dateComponents([.year, .month], from: month)
            let name = String(format: "usage-%04d-%02d.jsonl", parts.year ?? 0, parts.month ?? 0)
            urls.append(directory.appending(path: name, directoryHint: .notDirectory))
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return urls
    }

    /// Every call made from `since` to `now`, oldest first. Missing files mean no
    /// calls; lines that cannot be read are skipped.
    public func calls(since: Date, now: Date = Date()) -> [LocalCall] {
        files(since: since, now: now)
            .compactMap { try? Data(contentsOf: $0) }
            .flatMap { Self.parse($0) }
            .filter { $0.time >= since && $0.time <= now }
            .sorted { $0.time < $1.time }
    }

    static func parse(_ data: Data) -> [LocalCall] {
        String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .compactMap { parseLine(Substring($0)) }
    }

    static func parseLine(_ line: Substring) -> LocalCall? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let stamp = object["ts"] as? String,
              let time = parseTime(stamp)
        else { return nil }
        func int(_ key: String) -> Int { (object[key] as? NSNumber)?.intValue ?? 0 }
        return LocalCall(
            time: time,
            client: object["client"] as? String ?? "unknown",
            tool: object["tool"] as? String ?? "unknown",
            model: object["model"] as? String ?? "",
            promptTokens: int("prompt_tokens"),
            outputTokens: int("output_tokens"),
            totalMilliseconds: int("total_ms"),
            ok: object["ok"] as? Bool ?? true
        )
    }

    private static func parseTime(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }
}

/// Totals for one period.
public struct LocalUsageSummary: Sendable, Equatable {
    public struct ClientShare: Sendable, Equatable {
        public var client: String
        public var requests: Int
    }

    public var requests = 0
    public var failures = 0
    public var promptTokens = 0
    public var outputTokens = 0
    public var totalMilliseconds = 0
    /// Successful requests per client, the busiest first.
    public var clients: [ClientShare] = []

    public var tokens: Int { promptTokens + outputTokens }

    public init(calls: [LocalCall]) {
        var perClient: [String: Int] = [:]
        for call in calls {
            totalMilliseconds += call.totalMilliseconds
            guard call.ok else { failures += 1; continue }
            requests += 1
            promptTokens += call.promptTokens
            outputTokens += call.outputTokens
            perClient[call.client, default: 0] += 1
        }
        clients = perClient
            .map { ClientShare(client: $0.key, requests: $0.value) }
            .sorted { ($0.requests, $1.client) > ($1.requests, $0.client) }
    }
}

/// The periods the card can show.
public enum LocalPeriod: String, CaseIterable, Sendable {
    case today
    case week

    /// Start of the period: local midnight today, or local midnight six days ago.
    public func start(now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .today: return today
        case .week: return calendar.date(byAdding: .day, value: -6, to: today) ?? today
        }
    }
}
