import Foundation

enum WidgetLayout: String, CaseIterable, Codable, Sendable { case automatic, bars, rings, numbers }
enum WidgetPalette: String, CaseIterable, Codable, Sendable { case blue, service, accent, purple, green, orange, mono }
enum WidgetReset: String, CaseIterable, Codable, Sendable { case date, countdown, hidden }
enum WidgetChart: String, CaseIterable, Codable, Sendable { case bars, line, hidden }
enum WidgetDays: String, CaseIterable, Codable, Sendable { case week, fortnight }
enum WidgetChartSource: String, CaseIterable, Codable, Sendable { case automatic, codex, claude }
enum WidgetDestination: String, CaseIterable, Codable, Sendable { case automatic, cursor, codex, claude, settings }
enum WidgetLabels: String, CaseIterable, Codable, Sendable { case automatic, short, full }

struct WidgetDesign: Codable, Equatable, Sendable {
    var service: WidgetService = .all
    var remaining = false
    var preferred: String?
    var order: [String] = []
    var inverted: Set<String> = []
    var layout: WidgetLayout = .automatic
    var palette: WidgetPalette = .blue
    var icons = true
    var labels: WidgetLabels = .automatic
    var bold = false
    var reset: WidgetReset = .date
    var warningAt = 80
    var chart: WidgetChart = .bars
    var days: WidgetDays = .fortnight
    var source: WidgetChartSource = .automatic
    var destination: WidgetDestination = .automatic
    var title: String?

    struct Row: Identifiable {
        let id: String
        let title: String
        let service: WidgetService
        let reading: WidgetSnapshot.Reading?

        init(_ value: WidgetSnapshot.Reading) {
            id = value.id
            title = value.label
            service = WidgetService(rawValue: value.provider.id) ?? .all
            reading = value
        }

        init(unavailable id: String, title: String, service: WidgetService) {
            self.id = id
            self.title = title
            self.service = service
            reading = nil
        }
    }

    func displayRows(in snapshot: WidgetSnapshot, at date: Date, capacity: Int) -> [Row] {
        guard !order.isEmpty else {
            return snapshot.visibleReadings(at: date, service: service, preferred: preferred, capacity: capacity)
                .map(Row.init)
        }
        let available = snapshot.readings(at: date)
        var seen = Set<String>()
        let rows = order.compactMap { id -> Row? in
            guard seen.insert(id).inserted,
                  service == .all || id.hasPrefix(service.rawValue + "/") else { return nil }
            if let reading = available.first(where: { $0.id == id }) { return Row(reading) }
            // Never reserve slots for hidden fields, even if an old template still names them.
            guard let title = snapshot.fieldTitles[id],
                  let provider = WidgetService(rawValue: String(id.prefix { $0 != "/" })) else { return nil }
            return Row(unavailable: id, title: title, service: provider)
        }
        return Array(rows.prefix(capacity))
    }

    func showsRemaining(_ item: WidgetSnapshot.Reading) -> Bool {
        remaining != inverted.contains(item.id)
    }

    func activity(for rows: [WidgetSnapshot.Reading]) -> [WidgetSnapshot.Provider] {
        guard chart != .hidden else { return [] }
        var seen = Set<String>()
        return rows.compactMap { row in
            var provider = row.provider
            guard seen.insert(provider.id).inserted,
                  source == .automatic || source.rawValue == provider.id,
                  let levels = provider.activity, !levels.isEmpty else { return nil }
            provider.activity = Array(levels.suffix(days == .week ? 7 : 14))
            return provider
        }
    }

    func url(for service: WidgetService) -> URL {
        switch destination {
        case .settings: return WidgetService.settingsURL
        case .automatic: return service.url
        case .cursor: return WidgetService.cursor.url
        case .codex: return WidgetService.codex.url
        case .claude: return WidgetService.claude.url
        }
    }
}

enum WidgetSize: String, CaseIterable, Codable, Sendable {
    case small, medium, large

    var capacity: Int {
        switch self {
        case .small: return 3
        case .medium: return 5
        case .large: return 6
        }
    }
}

// Stable IDs keep a desktop widget linked across template renames.
struct WidgetTemplate: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let kind: WidgetService
    var name: String
    private var sizes: [String: WidgetDesign] = [:]

    init(kind: WidgetService) {
        id = kind.rawValue
        self.kind = kind
        name = ""
    }

    var isDefault: Bool { id == kind.rawValue }

    func duplicate(named name: String) -> Self {
        Self(copying: self, name: name)
    }

    private init(copying template: Self, name: String) {
        id = UUID().uuidString
        kind = template.kind
        self.name = name
        sizes = template.sizes
    }

    subscript(size: WidgetSize) -> WidgetDesign {
        get { sizes[size.rawValue] ?? WidgetDesign(service: kind) }
        set { sizes[size.rawValue] = newValue }
    }

    static func choices(for kind: WidgetService, in saved: [Self]) -> [Self] {
        let main = saved.first { $0.kind == kind && $0.isDefault } ?? Self(kind: kind)
        return [main] + saved.filter { $0.kind == kind && !$0.isDefault }
    }

    static func resolve(in saved: [Self], kind: WidgetService, size: WidgetSize,
                        id: String?, local: WidgetDesign) -> WidgetDesign {
        // Old widgets with manual overrides keep them until explicitly linked.
        if id == nil && local != WidgetDesign(service: kind) { return local }
        let choices = choices(for: kind, in: saved)
        return (choices.first { $0.id == id } ?? choices[0])[size]
    }
}
