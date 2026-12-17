import Foundation

/// Claude subscription limits from Claude Code's `/usage` command run in print mode.
///
/// `/usage` is a local command: it spends no tokens. Its JSON envelope carries the
/// limits as plain text in `result`, which `ClaudeUsageParser` reads.
///
/// Flags:
/// - `--no-session-persistence`: otherwise every poll leaves a session file in ~/.claude/projects.
/// - `--strict-mcp-config` and `--setting-sources project` (run from the temp folder, which has no
///   project settings): no MCP servers, plugins or user hooks start for a poll.
/// - Not `--bare`: bare mode never reads the OAuth login, so it cannot see the subscription.
public struct ClaudeProvider: UsageProvider {
    public let id = "claude"
    public let displayName = "Claude"

    public var executable: String
    public var timeout: TimeInterval
    private let runner: CommandRunning

    static let arguments = [
        "-p", "/usage",
        "--output-format", "json",
        "--no-session-persistence",
        "--strict-mcp-config",
        "--setting-sources", "project",
    ]

    public init(executable: String = defaultCLIPath("claude"), timeout: TimeInterval = 45, runner: CommandRunning = ProcessRunner()) {
        self.executable = executable
        self.timeout = timeout
        self.runner = runner
    }

    public func fetch() async throws -> ProviderReport {
        let result = try await runner.run(executable: executable, arguments: Self.arguments, timeout: timeout)
        let envelope = try ClaudeUsageParser.decodeEnvelope(result.stdout)
        if result.exitCode != 0 || envelope.isError == true {
            let message = envelope.result ?? result.stderrText
            throw ProviderError.commandFailed(exitCode: result.exitCode, message: message)
        }
        let now = Date()
        let windows = try ClaudeUsageParser.parse(envelope.result ?? "", now: now)
        let group = LimitGroup(id: "claude", name: "Claude", windows: windows)
        return ProviderReport(providerID: id, displayName: displayName, groups: [group], fetchedAt: now)
    }
}

public enum ClaudeUsageParser {
    struct Envelope: Decodable {
        var isError: Bool?
        var result: String?

        enum CodingKeys: String, CodingKey {
            case isError = "is_error"
            case result
        }
    }

    static func decodeEnvelope(_ data: Data) throws -> Envelope {
        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data) {
            return envelope
        }
        // Tolerate stray lines around the JSON object.
        let text = String(decoding: data, as: UTF8.self)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
           let envelope = try? JSONDecoder().decode(Envelope.self, from: Data(text[start...end].utf8)) {
            return envelope
        }
        throw ProviderError.unexpectedOutput("claude /usage did not return JSON")
    }

    /// Reads lines such as
    ///
    ///     Current session: 6% used · 22m of 5h · resets Dec 17 at 3:50am (Europe/Warsaw)
    ///     Current week (all models): 30% used · day 3 of 7 · resets Dec 21 at 1am (Europe/Warsaw)
    ///     Current week (Sonnet only): 12% used · resets Dec 21 at 1am (Europe/Warsaw)
    ///
    /// The session line is the 5-hour limit. "all models" is the main weekly limit and gets
    /// no label; other weekly limits keep their label.
    public static func parse(_ text: String, now: Date, fallbackTimeZone: TimeZone = .current) throws -> [LimitWindow] {
        var windows: [LimitWindow] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let match = firstMatch(limitLine, in: line) else { continue }

            let kind: LimitWindowKind = match["kind"]?.lowercased() == "session" ? .fiveHour : .weekly
            var label = match["label"]?.trimmingCharacters(in: .whitespaces)
            if label?.lowercased() == "all models" || label?.isEmpty == true { label = nil }
            guard let percent = match["percent"].flatMap(Double.init) else { continue }

            let resetsAt = (match["rest"] ?? "")
                .components(separatedBy: "·")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { $0.lowercased().hasPrefix("resets") }
                .flatMap { parseReset($0, now: now, fallbackTimeZone: fallbackTimeZone) }

            windows.append(LimitWindow(kind: kind, label: label, usedFraction: percent / 100, resetsAt: resetsAt))
        }
        guard !windows.isEmpty else {
            let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "(empty)"
            throw ProviderError.unexpectedOutput("no limits found in claude /usage output; it starts with: \(firstLine)")
        }
        return windows
    }

    /// "resets Dec 17 at 3:50am (Europe/Warsaw)", "resets Dec 21 at 1am", "resets 3:50am",
    /// "resets Dec 21 at 13:00". The text has no year: the nearest such moment that is not
    /// in the past is taken (a little slack covers a reset that happened seconds ago).
    static func parseReset(_ segment: String, now: Date, fallbackTimeZone: TimeZone) -> Date? {
        guard let match = firstMatch(resetSegment, in: segment),
              var hour = match["hour"].flatMap(Int.init) else { return nil }
        let minute = match["minute"].flatMap(Int.init) ?? 0
        if let ampm = match["ampm"]?.lowercased() {
            guard (1...12).contains(hour) else { return nil }
            if ampm == "am" { hour = hour == 12 ? 0 : hour } else { hour = hour == 12 ? 12 : hour + 12 }
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }

        let timeZone = match["tz"].flatMap(TimeZone.init(identifier:)) ?? fallbackTimeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let slack: TimeInterval = 60 * 60

        if let monthText = match["month"], let day = match["day"].flatMap(Int.init) {
            guard let month = monthNumber(monthText) else { return nil }
            let year = calendar.component(.year, from: now)
            for candidateYear in [year, year + 1] {
                let components = DateComponents(year: candidateYear, month: month, day: day, hour: hour, minute: minute)
                if let date = calendar.date(from: components), date >= now.addingTimeInterval(-slack) {
                    return date
                }
            }
            return nil
        }

        // Time only: today, or tomorrow if that time already passed.
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = hour
        components.minute = minute
        guard let today = calendar.date(from: components) else { return nil }
        return today >= now.addingTimeInterval(-slack) ? today : calendar.date(byAdding: .day, value: 1, to: today)
    }

    static func monthNumber(_ text: String) -> Int? {
        let prefix = text.prefix(3).lowercased()
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        return months.firstIndex(of: prefix).map { $0 + 1 }
    }

    // MARK: - Regular expressions

    private static let limitLine = try! NSRegularExpression(
        pattern: #"^Current\s+(?<kind>session|week)(?:\s*\((?<label>[^)]*)\))?\s*:\s*(?<percent>\d+(?:\.\d+)?)\s*%\s*used(?<rest>.*)$"#,
        options: [.caseInsensitive]
    )

    private static let resetSegment = try! NSRegularExpression(
        pattern: #"^resets\s+(?:(?<month>[A-Za-z]{3,9})\.?\s+(?<day>\d{1,2})(?:,\s*\d{4})?\s+(?:at\s+)?)?(?<hour>\d{1,2})(?::(?<minute>\d{2}))?\s*(?<ampm>am|pm)?\s*(?:\((?<tz>[^)]+)\))?\s*$"#,
        options: [.caseInsensitive]
    )

    private static let groupNames = ["kind", "label", "percent", "rest", "month", "day", "hour", "minute", "ampm", "tz"]

    private static func firstMatch(_ regex: NSRegularExpression, in text: String) -> [String: String]? {
        let range = NSRange(text.startIndex..., in: text)
        guard let result = regex.firstMatch(in: text, range: range) else { return nil }
        var groups: [String: String] = [:]
        for name in groupNames {
            let groupRange = result.range(withName: name)
            if groupRange.location != NSNotFound, let swiftRange = Range(groupRange, in: text) {
                groups[name] = String(text[swiftRange])
            }
        }
        return groups
    }
}
