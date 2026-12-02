import Foundation

enum Format {
    static func groups(_ count: Int) -> String { count == 1 ? "1 group" : "\(count) groups" }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func date(_ date: Date) -> String {
        date == .distantFuture ? "unknown" : date.formatted(date: .abbreviated, time: .omitted)
    }

    static func kbps(size: Int64, duration: Double) -> String? {
        guard duration > 0 else { return nil }
        return "\(Int((Double(size) * 8 / duration / 1000).rounded())) kbps"
    }

    static func monthYear(months: Int, from now: Date = Date()) -> String {
        let date = Calendar.current.date(byAdding: .month, value: months, to: now)!
        return date.formatted(.dateTime.month(.wide).year())
    }
}
