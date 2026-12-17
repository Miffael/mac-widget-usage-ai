import Foundation

/// Antigravity limits from `agy usage --json`.
///
/// The CLI answers with JSON: `command.data.groups[]`, each group with `buckets[]`
/// that carry `window` ("5h" | "weekly"), `remaining_fraction` (0...1) and an
/// optional `reset_time` (ISO 8601). Models in one group share its limits.
public struct AntigravityProvider: UsageProvider {
    public let id = "antigravity"
    public let displayName = "Antigravity"

    public var executable: String
    public var timeout: TimeInterval
    private let runner: CommandRunning

    public init(executable: String = defaultCLIPath("agy"), timeout: TimeInterval = 30, runner: CommandRunning = ProcessRunner()) {
        self.executable = executable
        self.timeout = timeout
        self.runner = runner
    }

    public func fetch() async throws -> ProviderReport {
        let result = try await runner.run(executable: executable, arguments: ["usage", "--json"], timeout: timeout)
        guard result.exitCode == 0 else {
            throw ProviderError.commandFailed(exitCode: result.exitCode, message: result.stderrText)
        }
        let groups = try AntigravityUsageParser.parse(result.stdout)
        return ProviderReport(providerID: id, displayName: displayName, groups: groups, fetchedAt: Date())
    }
}

public enum AntigravityUsageParser {
    public static func parse(_ data: Data) throws -> [LimitGroup] {
        let response: Response
        do {
            response = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ProviderError.unexpectedOutput("agy usage JSON could not be decoded: \(error)")
        }
        if let status = response.status, status != "SUCCESS" {
            throw ProviderError.unexpectedOutput("agy usage returned status \(status)")
        }
        guard let rawGroups = response.command?.data?.groups, !rawGroups.isEmpty else {
            throw ProviderError.unexpectedOutput("agy usage returned no limit groups")
        }

        let groups = rawGroups.map { group in
            LimitGroup(
                id: groupID(group),
                name: group.name,
                windows: group.buckets.compactMap { bucket in
                    guard let kind = windowKind(bucket.window) else { return nil }
                    return LimitWindow(
                        kind: kind,
                        usedFraction: 1 - bucket.remainingFraction,
                        resetsAt: bucket.resetTime.flatMap(parseISODate)
                    )
                }
            )
        }
        guard groups.contains(where: { !$0.windows.isEmpty }) else {
            throw ProviderError.unexpectedOutput("agy usage returned no known limit windows")
        }
        return groups
    }

    static func windowKind(_ raw: String) -> LimitWindowKind? {
        switch raw.lowercased() {
        case "5h", "five_hour", "fivehour": .fiveHour
        case "weekly", "week", "7d": .weekly
        default: nil
        }
    }

    /// Bucket ids look like "gemini-weekly" / "3p-5h": the part before the last dash
    /// names the group. Falls back to a slug of the group name.
    static func groupID(_ group: Response.Group) -> String {
        if let bucketID = group.buckets.first?.id, let dash = bucketID.lastIndex(of: "-"), dash > bucketID.startIndex {
            return String(bucketID[..<dash])
        }
        return group.name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    static func parseISODate(_ string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return ISO8601DateFormatter().date(from: trimmed) ?? withFraction.date(from: trimmed)
    }

    struct Response: Decodable {
        var status: String?
        var command: Command?

        struct Command: Decodable {
            var data: Payload?
        }

        struct Payload: Decodable {
            var groups: [Group]?
        }

        struct Group: Decodable {
            var name: String
            var buckets: [Bucket]
        }

        struct Bucket: Decodable {
            var id: String?
            var window: String
            var remainingFraction: Double
            var resetTime: String?

            enum CodingKeys: String, CodingKey {
                case id, window
                case remainingFraction = "remaining_fraction"
                case resetTime = "reset_time"
            }
        }
    }
}
