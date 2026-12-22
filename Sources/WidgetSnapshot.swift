import Foundation

struct WidgetSnapshot: Codable, Equatable {
    static let kind = "AIUsageLimits"
    static let group = "8P5Z5LY2WW.com.s1mba.aiusage"
    static let lifetime: TimeInterval = 3600

    struct Limit: Codable, Equatable {
        let percent: Int
        let reset: Date?
        let observed: Date

        init?(_ value: Double?, reset: Date?, observed: Date) {
            guard let value, value.isFinite, value >= 0 else { return nil }
            percent = value >= 100 ? 100 : min(Int(value.rounded()), 99)
            self.reset = reset
            self.observed = observed
        }

        var expiry: Date { min(reset ?? .distantFuture, observed.addingTimeInterval(lifetime)) }

        func isCurrent(at date: Date) -> Bool { date < expiry }
    }

    var language: String
    var cursor: Limit?
    var fiveHours: Limit?
    var week: Limit?

    static var location: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("limits.json")
    }

    static func read(from url: URL?) -> Self? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func write(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }

    func boundaries(after date: Date) -> [Date] {
        let times = [cursor, fiveHours, week].compactMap { $0?.expiry }.filter { $0 > date }
        return Set(times).sorted()
    }

    func needsReload(comparedTo old: Self, now: Date) -> Bool {
        guard language == old.language else { return true }
        return zip([cursor, fiveHours, week], [old.cursor, old.fiveHours, old.week]).contains { new, prior in
            new?.percent != prior?.percent || new?.reset != prior?.reset ||
                new?.isCurrent(at: now) != prior?.isCurrent(at: now)
        }
    }
}
