import Foundation

/// §6 formats, computed (DateFormatter is not Sendable under strict concurrency) and
/// locale-independent by construction: 24h device-clock times ("02:14"), dates "06-28".
enum PnFormat {
    static func hhmm(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    static func mmdd(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        return String(format: "%02d-%02d", parts.month ?? 0, parts.day ?? 0)
    }
}
