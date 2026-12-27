import Foundation

enum WidgetLayout: String, CaseIterable, Sendable { case automatic, bars, rings, numbers }
enum WidgetPalette: String, CaseIterable, Sendable { case blue, service, accent, purple, green, orange, mono }
enum WidgetReset: String, CaseIterable, Sendable { case date, countdown, hidden }
enum WidgetChart: String, CaseIterable, Sendable { case bars, line, hidden }
enum WidgetDays: String, CaseIterable, Sendable { case week, fortnight }
enum WidgetChartSource: String, CaseIterable, Sendable { case automatic, codex, claude }
enum WidgetDestination: String, CaseIterable, Sendable { case automatic, cursor, codex, claude, settings }
enum WidgetLabels: String, CaseIterable, Sendable { case automatic, short, full }

// These values are resolved from one widget's intent, never from app-wide defaults.
struct WidgetDesign {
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

    func readings(in snapshot: WidgetSnapshot, at date: Date, capacity: Int) -> [WidgetSnapshot.Reading] {
        guard !order.isEmpty else {
            return snapshot.visibleReadings(at: date, service: service, preferred: preferred, capacity: capacity)
        }
        // Keep the explicit selection exact. Never replace a hidden or expired limit with another one.
        let available = snapshot.readings(at: date)
        var seen = Set<String>()
        let rows = order.compactMap { id -> WidgetSnapshot.Reading? in
            guard seen.insert(id).inserted else { return nil }
            return available.first { $0.id == id && (service == .all || $0.provider.id == service.rawValue) }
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
