import Foundation
import Testing
@testable import UsageLimitsCore

@Suite struct AntigravityUsageParserTests {
    @Test func parsesRealOutput() throws {
        let groups = try AntigravityUsageParser.parse(Data(Fixtures.agyUsageJSON.utf8))
        #expect(groups.map(\.id) == ["gemini", "3p"])
        #expect(groups.map(\.name) == ["Gemini Models", "Claude and GPT models"])

        let geminiWeek = try #require(groups[0].window(.weekly))
        #expect(abs(geminiWeek.usedFraction - (1 - 0.6549833416938782)) < 1e-9)
        #expect(geminiWeek.resetsAt == Fixtures.date("2026-12-21T11:01:53Z"))

        let gemini5h = try #require(groups[0].window(.fiveHour))
        #expect(gemini5h.usedFraction == 0)

        let thirdPartyWeek = try #require(groups[1].window(.weekly))
        #expect(thirdPartyWeek.usedFraction == 0)
        #expect(thirdPartyWeek.resetsAt == nil, "an untouched limit has no reset time")
    }

    @Test func acceptsFractionalSecondsAndEmptyReset() throws {
        #expect(AntigravityUsageParser.parseISODate("2026-12-21T11:01:53.123Z") != nil)
        #expect(AntigravityUsageParser.parseISODate("") == nil)
    }

    @Test func groupIDFallsBackToNameSlug() throws {
        let json = #"{"status":"SUCCESS","command":{"data":{"groups":[{"name":"New Models!","buckets":[{"window":"5h","remaining_fraction":0.5}]}]}}}"#
        let groups = try AntigravityUsageParser.parse(Data(json.utf8))
        #expect(groups[0].id == "new-models")
        #expect(groups[0].window(.fiveHour)?.usedFraction == 0.5)
    }

    @Test func skipsUnknownWindows() throws {
        let json = #"{"status":"SUCCESS","command":{"data":{"groups":[{"name":"G","buckets":[{"id":"g-month","window":"monthly","remaining_fraction":0.5},{"id":"g-5h","window":"5h","remaining_fraction":0.25}]}]}}}"#
        let groups = try AntigravityUsageParser.parse(Data(json.utf8))
        #expect(groups[0].windows.count == 1)
        #expect(groups[0].windows[0].usedFraction == 0.75)
    }

    @Test func failedStatusThrows() {
        let json = #"{"status":"ERROR","command":{"data":{"groups":[]}}}"#
        #expect(throws: ProviderError.self) {
            try AntigravityUsageParser.parse(Data(json.utf8))
        }
    }

    @Test func garbageThrows() {
        #expect(throws: ProviderError.self) {
            try AntigravityUsageParser.parse(Data("not json".utf8))
        }
    }

    @Test func providerReportsNonZeroExit() async {
        let runner = FakeRunner(stdout: Data(), exitCode: 2, stderr: "not signed in")
        await #expect(throws: ProviderError.commandFailed(exitCode: 2, message: "not signed in")) {
            try await AntigravityProvider(runner: runner).fetch()
        }
    }

    @Test func missingCLIIsReported() async {
        let provider = AntigravityProvider(executable: "/nonexistent/agy")
        await #expect(throws: ProviderError.cliNotFound(path: "/nonexistent/agy")) {
            try await provider.fetch()
        }
    }
}
