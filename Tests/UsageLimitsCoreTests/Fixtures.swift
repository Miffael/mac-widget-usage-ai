import Foundation
@testable import UsageLimitsCore

/// Real CLI output recorded on 2026-12-16 (agy 1.5.30, Claude Code 2.1.335), trimmed.
enum Fixtures {
    static let claudeUsageText = """
    You are currently using your subscription to power your Claude Code usage

    Current session: 6% used · 22m of 5h · resets Dec 17 at 3:50am (Europe/Warsaw)
    Current week (all models): 30% used · day 3 of 7 · resets Dec 21 at 1am (Europe/Warsaw)

    What's contributing to your usage?
    Approximate · sessions on this machine only · shares overlap

    Last 24h · 301 requests · 5 sessions
      84%  Review sessions active over many hours · whole sessions with requests in 8 or more separate hours
      74%  Start fresh when you switch tasks · run /clear
    """

    static func claudeEnvelope(result: String, isError: Bool = false) -> Data {
        let object: [String: Any] = [
            "is_error": isError, "num_turns": 0, "subtype": "success",
            "result": result, "local_command": "usage", "type": "result",
        ]
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static let agyUsageJSON = #"""
    {"conversation_id":"","status":"SUCCESS","response":"Gemini Models\tWeekly Limit Remaining\t65%\t2026-12-21T11:01:53Z\n","duration_seconds":0,"num_turns":0,"usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0,"cache_read_tokens":0,"total_tokens":0},"command":{"name":"usage","data":{"description":"Within each group, models share a weekly limit and a 5-hour limit.","groups":[{"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","description":"You have used some of your weekly limit, it will fully refresh in 4 days, 12 hours.","window":"weekly","remaining_fraction":0.6549833416938782,"reset_time":"2026-12-21T11:01:53Z"},{"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1,"reset_time":"2026-12-17T03:11:58Z"}]},{"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1},{"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1}]}]}}}
    """#

    static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }
}

/// Returns recorded output instead of starting a process.
struct FakeRunner: CommandRunning {
    var result: CommandResult

    init(stdout: Data, exitCode: Int32 = 0, stderr: String = "") {
        result = CommandResult(exitCode: exitCode, stdout: stdout, stderr: Data(stderr.utf8))
    }

    func run(executable: String, arguments: [String], timeout: TimeInterval) async throws -> CommandResult {
        result
    }
}
