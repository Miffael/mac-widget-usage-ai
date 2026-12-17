import Foundation
import Testing
@testable import UsageLimitsCore

@Suite struct ClaudeUsageParserTests {
    // 23:00 in Warsaw (UTC+1 in December).
    let now = Fixtures.date("2026-12-16T22:00:00Z")
    let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    @Test func parsesRealOutput() throws {
        let windows = try ClaudeUsageParser.parse(Fixtures.claudeUsageText, now: now)
        #expect(windows.count == 2)

        let session = try #require(windows.first { $0.kind == .fiveHour })
        #expect(session.label == nil)
        #expect(abs(session.usedFraction - 0.06) < 1e-9)
        #expect(session.resetsAt == Fixtures.date("2026-12-17T02:50:00Z"))

        let week = try #require(windows.first { $0.kind == .weekly })
        #expect(week.label == nil, "'all models' is the main weekly limit")
        #expect(abs(week.usedFraction - 0.30) < 1e-9)
        #expect(week.resetsAt == Fixtures.date("2026-12-21T00:00:00Z"))
    }

    @Test func keepsLabelsOfExtraWeeklyLimits() throws {
        let text = """
        Current session: 10% used · resets Dec 17 at 3:50am (Europe/Warsaw)
        Current week (all models): 30% used · resets Dec 21 at 1am (Europe/Warsaw)
        Current week (Sonnet only): 12.5% used · resets Dec 21 at 1am (Europe/Warsaw)
        """
        let windows = try ClaudeUsageParser.parse(text, now: now)
        #expect(windows.count == 3)
        let sonnet = try #require(windows.first { $0.label == "Sonnet only" })
        #expect(sonnet.kind == .weekly)
        #expect(abs(sonnet.usedFraction - 0.125) < 1e-9)

        let group = LimitGroup(id: "claude", name: "Claude", windows: windows)
        #expect(group.window(.weekly)?.label == nil, "the unlabeled weekly limit is the main one")
    }

    @Test func twelveAmIsMidnight() throws {
        let date = ClaudeUsageParser.parseReset("resets Dec 21 at 12:59am (Europe/Warsaw)", now: now, fallbackTimeZone: warsaw)
        #expect(date == Fixtures.date("2026-12-20T23:59:00Z"))
    }

    @Test func twelvePmIsNoon() throws {
        let date = ClaudeUsageParser.parseReset("resets Dec 21 at 12pm (Europe/Warsaw)", now: now, fallbackTimeZone: warsaw)
        #expect(date == Fixtures.date("2026-12-21T11:00:00Z"))
    }

    @Test func resetInJanuaryRollsToNextYear() throws {
        let lateDecember = Fixtures.date("2026-12-30T12:00:00Z")
        let date = ClaudeUsageParser.parseReset("resets Jan 2 at 1am (Europe/Warsaw)", now: lateDecember, fallbackTimeZone: warsaw)
        #expect(date == Fixtures.date("2027-01-02T00:00:00Z"))
    }

    @Test func timeOnlyMeansNextOccurrence() throws {
        // 15:50 already passed today in Warsaw (it is 23:00), so it is tomorrow.
        let date = ClaudeUsageParser.parseReset("resets 3:50pm (Europe/Warsaw)", now: now, fallbackTimeZone: warsaw)
        #expect(date == Fixtures.date("2026-12-17T14:50:00Z"))
    }

    @Test func missingTimeZoneUsesFallback() throws {
        let date = ClaudeUsageParser.parseReset("resets Dec 21 at 1am", now: now, fallbackTimeZone: TimeZone(identifier: "UTC")!)
        #expect(date == Fixtures.date("2026-12-21T01:00:00Z"))
    }

    @Test func lineWithoutResetHasNoDate() throws {
        let windows = try ClaudeUsageParser.parse("Current session: 0% used", now: now)
        #expect(windows.count == 1)
        #expect(windows[0].resetsAt == nil)
        #expect(windows[0].usedFraction == 0)
    }

    @Test func usageAboveHundredIsClamped() throws {
        let windows = try ClaudeUsageParser.parse("Current session: 104% used · resets Dec 17 at 3:50am", now: now)
        #expect(windows[0].usedFraction == 1)
    }

    @Test func textWithoutLimitsThrows() {
        let apiKeyText = "Total cost: $0.0000\nUsage: 0 input, 0 output"
        #expect(throws: ProviderError.self) {
            try ClaudeUsageParser.parse(apiKeyText, now: now)
        }
    }

    @Test func envelopeWithStrayLinesDecodes() throws {
        var data = Data("warning: something\n".utf8)
        data.append(Fixtures.claudeEnvelope(result: "Current session: 1% used"))
        let envelope = try ClaudeUsageParser.decodeEnvelope(data)
        #expect(envelope.result == "Current session: 1% used")
    }

    @Test func providerBuildsOneClaudeGroup() async throws {
        let runner = FakeRunner(stdout: Fixtures.claudeEnvelope(result: Fixtures.claudeUsageText))
        let report = try await ClaudeProvider(runner: runner).fetch()
        #expect(report.providerID == "claude")
        #expect(report.groups.map(\.id) == ["claude"])
        #expect(report.groups[0].window(.fiveHour) != nil)
        #expect(report.groups[0].window(.weekly) != nil)
    }

    @Test func providerReportsCLIError() async throws {
        let runner = FakeRunner(stdout: Fixtures.claudeEnvelope(result: "Not logged in", isError: true), exitCode: 1)
        await #expect(throws: ProviderError.commandFailed(exitCode: 1, message: "Not logged in")) {
            try await ClaudeProvider(runner: runner).fetch()
        }
    }
}
