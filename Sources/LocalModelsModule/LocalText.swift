import Foundation

/// Texts of the local-models card. Kept apart from the views so they can be tested.
enum LocalText {
    static func period(_ period: LocalPeriod) -> String {
        period == .today ? "Сегодня" : "7 дней"
    }

    /// 850 → "850", 12 345 → "12,3 тыс", 456 789 → "457 тыс", 1 234 567 → "1,2 млн".
    static func count(_ value: Int) -> String {
        switch value {
        case ..<1000: return "\(value)"
        case ..<100_000: return decimal(Double(value) / 1000) + " тыс"
        case ..<1_000_000: return "\(Int((Double(value) / 1000).rounded())) тыс"
        default: return decimal(Double(value) / 1_000_000) + " млн"
        }
    }

    /// Model time: "0 с", "<1 с", "42 с", "12 мин", "1 ч 5 мин".
    static func duration(milliseconds: Int) -> String {
        if milliseconds <= 0 { return "0 с" }
        if milliseconds < 1000 { return "<1 с" }
        let seconds = Int((Double(milliseconds) / 1000).rounded())
        if seconds < 60 { return "\(seconds) с" }
        let minutes = Int((Double(seconds) / 60).rounded())
        if minutes < 60 { return "\(minutes) мин" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) ч" : "\(hours) ч \(rest) мин"
    }

    /// 1 → "запрос", 3 → "запроса", 5 → "запросов", 21 → "запрос".
    static func requests(_ count: Int) -> String {
        let lastTwo = count % 100
        let last = count % 10
        if (11...14).contains(lastTwo) { return "запросов" }
        switch last {
        case 1: return "запрос"
        case 2...4: return "запроса"
        default: return "запросов"
        }
    }

    static func client(_ id: String) -> String {
        switch id.lowercased() {
        case "claude": return "Claude"
        case "antigravity": return "Antigravity"
        default: return id.prefix(1).uppercased() + id.dropFirst()
        }
    }

    /// 18 146 867 483 → "18 ГБ", 6 200 000 000 → "6,2 ГБ".
    static func gigabytes(_ bytes: Int64) -> String {
        let value = Double(bytes) / 1_000_000_000
        return (value >= 10 ? "\(Int(value.rounded()))" : decimal(value)) + " ГБ"
    }

    /// The line about Ollama's state under the numbers.
    static func ollama(_ state: OllamaState?) -> String {
        switch state {
        case nil: return "Проверяю Ollama…"
        case .unreachable: return "Ollama не запущена"
        case .running(let models) where models.isEmpty: return "Ollama запущена, модели выгружены"
        case .running(let models):
            let total = models.reduce(Int64(0)) { $0 + $1.bytes }
            let names = models.map(\.name).joined(separator: ", ")
            return "В памяти: \(names) · \(gigabytes(total))"
        }
    }

    /// One decimal place with a comma; "12,0" becomes "12".
    private static func decimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded))" }
        return String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
    }
}
