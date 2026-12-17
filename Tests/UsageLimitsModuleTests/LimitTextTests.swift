import Foundation
import Testing
import UsageLimitsCore
@testable import UsageLimitsModule

@Suite struct LimitTextTests {
    let now = ISO8601DateFormatter().date(from: "2026-12-16T22:00:00Z")!

    static let relativeCases: [(Double, String)] = [
        (30, "сейчас"),
        (2470, "через 42 мин"),
        (10800, "через 3 ч"),
        (11550, "через 3 ч 12 мин"),
    ]

    @Test(arguments: relativeCases)
    func relativeReset(seconds: Double, expected: String) {
        #expect(LimitText.reset(now.addingTimeInterval(seconds), now: now) == expected)
    }

    @Test func farResetShowsWeekdayAndTime() {
        // Monday 21 Dec 2026, 01:00 in Warsaw.
        let date = ISO8601DateFormatter().date(from: "2026-12-21T00:00:00Z")!
        let text = LimitText.reset(date, now: now, timeZone: TimeZone(identifier: "Europe/Warsaw")!)
        #expect(text == "Пн 01:00")
    }

    @Test func missingResetMeansNotStarted() {
        #expect(LimitText.reset(nil, now: now) == "не начат")
    }

    @Test(arguments: [
        ("Gemini Models", "Gemini"),
        ("Claude and GPT models", "Claude · GPT"),
        ("Claude", "Claude"),
    ])
    func shortGroupNames(name: String, expected: String) {
        #expect(LimitText.shortGroupName(name) == expected)
    }

    @Test func mainWindowIsTheMostUsedGroup() {
        let report = ProviderReport(providerID: "x", displayName: "X", groups: [
            LimitGroup(id: "a", name: "A", windows: [LimitWindow(kind: .weekly, usedFraction: 0.2)]),
            LimitGroup(id: "b", name: "B", windows: [LimitWindow(kind: .weekly, usedFraction: 0.7)]),
        ], fetchedAt: now)
        #expect(LimitText.mainWindow(report, kind: .weekly)?.usedFraction == 0.7)
        #expect(LimitText.mainWindow(report, kind: .fiveHour) == nil)
    }
}
