import Foundation
import UsageLimitsCore

/// Texts of the usage card. Kept apart from the views so they can be tested.
enum LimitText {
    static func title(_ kind: LimitWindowKind) -> String {
        kind == .fiveHour ? "5 часов" : "Неделя"
    }

    static func short(_ kind: LimitWindowKind) -> String {
        kind == .fiveHour ? "5ч" : "Нед"
    }

    static func percent(_ fraction: Double) -> Int {
        Int((fraction * 100).rounded())
    }

    /// "Gemini Models" → "Gemini", "Claude and GPT models" → "Claude · GPT".
    static func shortGroupName(_ name: String) -> String {
        var result = name
        for suffix in [" Models", " models"] where result.hasSuffix(suffix) {
            result = String(result.dropLast(suffix.count))
        }
        return result.replacingOccurrences(of: " and ", with: " · ")
    }

    /// When the limit resets, relative to `now`, shown under the caption "сброс":
    /// "через 42 мин", "через 3 ч 12 мин", "Пн 01:00".
    /// No date means the window has not started yet (nothing used).
    static func reset(_ date: Date?, now: Date, timeZone: TimeZone = .current) -> String {
        guard let date else { return "не начат" }
        let seconds = date.timeIntervalSince(now)
        if seconds <= 60 { return "сейчас" }
        if seconds < 3600 { return "через \(Int((seconds / 60).rounded(.up))) мин" }
        if seconds < 24 * 3600 {
            let totalMinutes = Int(seconds / 60)
            let hours = totalMinutes / 60
            let minutes = totalMinutes % 60
            return minutes == 0 ? "через \(hours) ч" : "через \(hours) ч \(minutes) мин"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEEEEE HH:mm"
        return formatter.string(from: date)
    }

    /// The window the switch talks about: of all groups, the most used one of this kind.
    static func mainWindow(_ report: ProviderReport, kind: LimitWindowKind) -> LimitWindow? {
        report.groups.compactMap { $0.window(kind) }.max { $0.usedFraction < $1.usedFraction }
    }
}
