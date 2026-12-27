import Foundation

// Keep exact records for the longest selectable period. A day-aligned cutoff
// avoids rebuilding the history on each timer tick.
struct SessionHistory {
    private(set) var days: [Date: Int64] = [:]
    private(set) var sessions: [String: Int] = [:]
    private(set) var lifetime: Int64 = 0

    static func cutoff(at now: Date) -> Date {
        Calendar.current.startOfDay(for: now.addingTimeInterval(-30 * 86400))
    }

    mutating func add(day: Date, tokens: Int64, session: String, count: Int = 1) {
        days[day, default: 0] += tokens
        if count < 0 && days[day] == 0 { days[day] = nil }
        lifetime += tokens
        if !session.isEmpty {
            sessions[session, default: 0] += count
            if sessions[session] == 0 { sessions[session] = nil }
        }
    }

    mutating func merge(_ other: Self) {
        days.merge(other.days, uniquingKeysWith: +)
        sessions.merge(other.sessions, uniquingKeysWith: +)
        lifetime += other.lifetime
    }

    func sessionCount<S: Sequence>(including recent: S) -> Int where S.Element == String {
        sessions.count + Set(recent.filter { !$0.isEmpty && sessions[$0] == nil }).count
    }
}
