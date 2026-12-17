import Foundation
import ModuleKit
import Testing
@testable import LocalModelsModule

private func date(_ text: String) -> Date {
    try! Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
}

@Suite struct LocalUsageJournalTests {
    private func makeJournal(_ files: [String: String]) throws -> LocalUsageJournal {
        let folder = FileManager.default.temporaryDirectory.appending(path: "journal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in files {
            try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
        }
        return LocalUsageJournal(directory: folder)
    }

    @Test func readsBothBridgeFormatsAcrossMonthsAndSkipsBrokenLines() throws {
        // The Node bridge writes compact JSON, the Python bridge puts spaces after colons.
        let journal = try makeJournal([
            "usage-2026-11.jsonl": """
            {"v":1,"ts":"2026-11-29T10:00:00.000Z","client":"claude","tool":"ask","model":"m","prompt_tokens":1,"output_tokens":1,"total_ms":1,"load_ms":0,"ok":true}
            {"v":1,"ts":"2026-11-30T23:30:00.000Z","client":"claude","tool":"extract","model":"qwen3-coder:30b","prompt_tokens":1200,"output_tokens":300,"total_ms":4100,"load_ms":900,"ok":true}

            """,
            "usage-2026-12.jsonl": """
            not json
            {"v": 1, "ts": "2026-12-01T08:00:00.500Z", "client": "antigravity", "tool": "ask", "model": "gemma4:26b", "prompt_tokens": 50, "output_tokens": 20, "total_ms": 900, "load_ms": 1, "ok": true}
            {"v":1,"ts":"2026-12-01T09:00:00.000Z","client":"claude","tool":"ask","model":"x","prompt_tokens":0,"output_tokens":0,"total_ms":2,"load_ms":0,"ok":false}
            """,
        ])

        let calls = journal.calls(since: date("2026-11-30T00:00:00.000Z"), now: date("2026-12-02T00:00:00.000Z"))
        #expect(calls.map(\.client) == ["claude", "antigravity", "claude"])
        #expect(calls[0] == LocalCall(time: date("2026-11-30T23:30:00.000Z"), client: "claude", tool: "extract",
                                      model: "qwen3-coder:30b", promptTokens: 1200, outputTokens: 300, totalMilliseconds: 4100))
        #expect(calls[2].ok == false)
    }

    @Test func missingFolderMeansNoCalls() {
        let journal = LocalUsageJournal(directory: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)"))
        #expect(journal.calls(since: .distantPast.addingTimeInterval(1e10), now: Date()).isEmpty)
    }

    @Test func picksTheMonthFilesOfThePeriod() {
        let journal = LocalUsageJournal(directory: URL(fileURLWithPath: "/j"))
        let names = journal.files(since: date("2026-12-28T00:00:00.000Z"), now: date("2027-01-02T00:00:00.000Z"))
            .map(\.lastPathComponent)
        #expect(names == ["usage-2026-12.jsonl", "usage-2027-01.jsonl"])
    }
}

@Suite struct LocalUsageSummaryTests {
    @Test func countsSuccessfulCallsAndSplitsThemByClient() {
        let t = Date()
        let summary = LocalUsageSummary(calls: [
            LocalCall(time: t, client: "antigravity", model: "m", promptTokens: 10, outputTokens: 5, totalMilliseconds: 100),
            LocalCall(time: t, client: "claude", model: "m", promptTokens: 100, outputTokens: 50, totalMilliseconds: 1000),
            LocalCall(time: t, client: "claude", model: "m", promptTokens: 200, outputTokens: 60, totalMilliseconds: 2000),
            LocalCall(time: t, client: "claude", model: "m", promptTokens: 0, outputTokens: 0, totalMilliseconds: 7, ok: false),
        ])
        #expect(summary.requests == 3)
        #expect(summary.failures == 1)
        #expect(summary.promptTokens == 310)
        #expect(summary.outputTokens == 115)
        #expect(summary.tokens == 425)
        #expect(summary.totalMilliseconds == 3107, "time spent on failed calls counts too")
        #expect(summary.clients == [.init(client: "claude", requests: 2), .init(client: "antigravity", requests: 1)])
    }

    @Test func weekStartsSixDaysBeforeTodayAtMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        let now = date("2026-12-17T11:00:00.000Z")
        #expect(LocalPeriod.today.start(now: now, calendar: calendar) == date("2026-12-16T23:00:00.000Z"))
        #expect(LocalPeriod.week.start(now: now, calendar: calendar) == date("2026-12-10T23:00:00.000Z"))
    }
}

@Suite struct LocalTextTests {
    @Test(arguments: [(0, "0"), (850, "850"), (12_345, "12,3 тыс"), (12_000, "12 тыс"), (456_789, "457 тыс"), (1_234_567, "1,2 млн")])
    func counts(value: Int, text: String) {
        #expect(LocalText.count(value) == text)
    }

    @Test(arguments: [(0, "0 с"), (400, "<1 с"), (42_300, "42 с"), (12 * 60_000 + 20_000, "12 мин"), (65 * 60_000, "1 ч 5 мин"), (120 * 60_000, "2 ч")])
    func durations(ms: Int, text: String) {
        #expect(LocalText.duration(milliseconds: ms) == text)
    }

    @Test(arguments: [(1, "запрос"), (3, "запроса"), (5, "запросов"), (11, "запросов"), (21, "запрос"), (112, "запросов")])
    func requestWord(count: Int, word: String) {
        #expect(LocalText.requests(count) == word)
    }

    @Test func ollamaLine() {
        #expect(LocalText.ollama(.unreachable) == "Ollama не запущена")
        #expect(LocalText.ollama(.running([])) == "Ollama запущена, модели выгружены")
        #expect(LocalText.ollama(.running([.init(name: "qwen3-coder:30b", bytes: 18_146_867_483)])) == "В памяти: qwen3-coder:30b · 18 ГБ")
    }

    @Test func parsesPsAnswer() {
        let data = Data(#"{"models":[{"name":"gemma4:26b","size":16146867483,"size_vram":16146867483}]}"#.utf8)
        #expect(OllamaState.parse(data) == .running([.init(name: "gemma4:26b", bytes: 16_146_867_483)]))
        #expect(OllamaState.parse(Data("oops".utf8)) == nil)
    }
}

/// A source that returns fixed data.
private struct FixedSource: LocalModelsSource {
    let all: [LocalCall]
    let state: OllamaState
    func calls(since: Date, now: Date) async -> [LocalCall] { all.filter { $0.time >= since && $0.time <= now } }
    func ollamaState() async -> OllamaState { state }
}

@MainActor
@Suite struct LocalModelsModuleTests {
    @Test func periodsSplitTheWeekFromToday() async {
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: now))!
        let module = LocalModelsModule(source: FixedSource(all: [
            LocalCall(time: yesterday, client: "claude", model: "m", promptTokens: 10, outputTokens: 1, totalMilliseconds: 10),
            LocalCall(time: now.addingTimeInterval(-1), client: "antigravity", model: "m", promptTokens: 5, outputTokens: 1, totalMilliseconds: 10),
        ], state: .running([])))

        #expect(module.level == .unknown)
        await module.refresh()
        #expect(module.level == .normal)
        #expect(module.ollama == .running([]))
        #expect(module.summary(for: .today, now: now).requests == 1)
        #expect(module.summary(for: .week, now: now).requests == 2)
    }

    @Test func neverRaisesTheDropLevel() async {
        let module = LocalModelsModule(source: FixedSource(all: [], state: .unreachable))
        let host = ModuleHost(modules: [module])
        await host.refreshAll()
        #expect(host.level == .normal)
    }
}
