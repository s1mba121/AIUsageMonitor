import Foundation

enum WidgetService: String, Codable, CaseIterable, Sendable {
    case all, cursor, codex, claude

    static let settingsURL = URL(string: "aiusage://settings/widgets")!

    var title: String {
        switch self {
        case .all: return "AI Usage"
        case .cursor: return "Cursor"
        case .codex: return "Codex"
        case .claude: return "Claude"
        }
    }

    var url: URL {
        URL(string: self == .all ? "aiusage://usage" : "aiusage://usage/\(rawValue)")!
    }

    init?(url: URL) {
        guard let service = Self.allCases.first(where: { $0.url == url }) else { return nil }
        self = service
    }
}

struct WidgetSnapshot: Codable, Equatable {
    static let kind = "AIUsageLimits"
    static let group = "8P5Z5LY2WW.com.s1mba.aiusage"
    static let lifetime: TimeInterval = 3600
    static let currentVersion = 3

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

        func percent(remaining: Bool) -> Int { remaining ? 100 - percent : percent }

        var expiry: Date { min(reset ?? .distantFuture, observed.addingTimeInterval(lifetime)) }

        func isCurrent(at date: Date) -> Bool { date < expiry }
    }

    struct Gauge: Codable, Equatable {
        let id: String
        let title: String
        var limit: Limit
    }

    struct Provider: Codable, Equatable {
        let id: String
        let title: String
        let icon: String?
        let symbol: String?
        var gauges: [Gauge]
        // Each bar is relative to this service's peak. Never persist raw token counts.
        var activity: [Int]? = nil

        static func activityLevels(_ tokens: [Int64]) -> [Int]? {
            let days = tokens.suffix(14)
            guard let peak = days.max(), peak > 0 else { return nil }
            return days.map { $0 <= 0 ? 0 : max(1, Int((100 * Double($0) / Double(peak)).rounded())) }
        }
    }

    var version: Int
    var language: String
    var providers: [Provider]
    var order: [String] = []
    var templates: [WidgetTemplate] = []
    // Only permitted labels. Their presence does not imply a current measurement.
    var fieldTitles: [String: String] = [:]

    struct Reading: Identifiable {
        let provider: Provider
        let gauge: Gauge
        var id: String { provider.id + "/" + gauge.id }
        var label: String {
            gauge.id == "quota" ? provider.title : "\(provider.title) · \(gauge.title)"
        }
    }

    func readings(at date: Date) -> [Reading] {
        let values = currentProviders(at: date).flatMap { provider in
            provider.gauges.map { Reading(provider: provider, gauge: $0) }
        }
        guard !order.isEmpty else { return values }
        return values.sorted {
            (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count)
        }
    }

    func visibleReadings(at date: Date, service: WidgetService, preferred: String? = nil,
                         capacity: Int) -> [Reading] {
        var items = readings(at: date).filter { service == .all || $0.provider.id == service.rawValue }
        if let preferred {
            items = items.filter { $0.gauge.id == preferred } + items.filter { $0.gauge.id != preferred }
        }
        guard items.count > capacity else { return items }
        // Reserve one slot per service, then fill unused slots in the configured order.
        var seen = Set<String>()
        let first = items.filter { seen.insert($0.provider.id).inserted }
        let extras = items.filter { item in !first.contains { $0.id == item.id } }
        return Array((first + extras).prefix(capacity))
    }

    init(language: String, providers: [Provider] = []) {
        version = Self.currentVersion
        self.language = language
        self.providers = providers
    }

    private enum CodingKeys: String, CodingKey {
        case version, language, providers, order, templates, fieldTitles
        case cursor, fiveHours, week
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        language = try container.decode(String.self, forKey: .language)
        order = try container.decodeIfPresent([String].self, forKey: .order) ?? []
        fieldTitles = try container.decodeIfPresent([String: String].self, forKey: .fieldTitles) ?? [:]
        templates = (try? container.decode([WidgetTemplate].self, forKey: .templates)) ?? []
        if let stored = try container.decodeIfPresent([Provider].self, forKey: .providers) {
            version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
            providers = stored
        } else {
            version = 1
            providers = Self.migrateLegacy(container, language: language)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentVersion, forKey: .version)
        try container.encode(language, forKey: .language)
        try container.encode(providers, forKey: .providers)
        if !fieldTitles.isEmpty { try container.encode(fieldTitles, forKey: .fieldTitles) }
        if !templates.isEmpty { try container.encode(templates, forKey: .templates) }
        if !order.isEmpty { try container.encode(order, forKey: .order) }
    }

    private static func migrateLegacy(_ container: KeyedDecodingContainer<CodingKeys>, language: String) -> [Provider] {
        let cursor = try? container.decodeIfPresent(Limit.self, forKey: .cursor)
        let fiveHours = try? container.decodeIfPresent(Limit.self, forKey: .fiveHours)
        let week = try? container.decodeIfPresent(Limit.self, forKey: .week)
        let russian = language == "ru"
        var result: [Provider] = []
        if let cursor {
            result.append(Provider(
                id: "cursor", title: "Cursor", icon: "cursor", symbol: "cursorarrow.rays",
                gauges: [Gauge(id: "quota", title: russian ? "Лимит" : "Quota", limit: cursor)]
            ))
        }
        var codex: [Gauge] = []
        if let fiveHours {
            codex.append(Gauge(id: "primary", title: russian ? "5 часов" : "5 hours", limit: fiveHours))
        }
        if let week {
            codex.append(Gauge(id: "secondary", title: russian ? "Неделя" : "Week", limit: week))
        }
        if !codex.isEmpty {
            result.append(Provider(
                id: "codex", title: "Codex", icon: "codex", symbol: "chevron.left.forwardslash.chevron.right",
                gauges: codex
            ))
        }
        return result
    }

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

    var hasReadings: Bool {
        providers.contains { !$0.gauges.isEmpty }
    }

    func boundaries(after date: Date) -> [Date] {
        let times = providers.flatMap(\.gauges).compactMap(\.limit.expiry).filter { $0 > date }
        return Set(times).sorted()
    }

    func currentProviders(at date: Date) -> [Provider] {
        providers.compactMap { provider in
            let gauges = provider.gauges.filter { $0.limit.isCurrent(at: date) }
            guard !gauges.isEmpty else { return nil }
            var current = provider
            current.gauges = gauges
            return current
        }
    }

    func needsReload(comparedTo old: Self, now: Date) -> Bool {
        guard fieldTitles == old.fieldTitles, templates == old.templates, order == old.order,
              language == old.language, providers.count == old.providers.count else { return true }
        for (new, prior) in zip(providers, old.providers) {
            guard new.id == prior.id, new.title == prior.title, new.icon == prior.icon,
                  new.symbol == prior.symbol, new.activity == prior.activity, new.gauges.count == prior.gauges.count else { return true }
            for (left, right) in zip(new.gauges, prior.gauges) {
                guard left.id == right.id, left.title == right.title,
                      left.limit.percent == right.limit.percent, left.limit.reset == right.limit.reset,
                      left.limit.isCurrent(at: now) == right.limit.isCurrent(at: now) else { return true }
            }
        }
        return false
    }
}
