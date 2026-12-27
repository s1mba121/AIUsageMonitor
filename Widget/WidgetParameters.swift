import AppIntents

extension WidgetService: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.service"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .all: "widget.all", .cursor: "Cursor", .codex: "Codex", .claude: "Claude"
    ]
}

enum WidgetFocus: String, AppEnum {
    case automatic, primary, secondary
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.focus"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "widget.automatic", .primary: "period.hours5", .secondary: "limit.week"
    ]
}

struct WidgetMetric: AppEntity {
    let id: String
    let displayRepresentation: DisplayRepresentation
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.metric"
    static var defaultQuery = MetricQuery()
    static let all: [Self] = [
        .init(id: "cursor/quota", displayRepresentation: "Cursor"),
        .init(id: "codex/primary", displayRepresentation: "widget.codex5"),
        .init(id: "codex/secondary", displayRepresentation: "widget.codexWeek"),
        .init(id: "claude/primary", displayRepresentation: "widget.claude5"),
        .init(id: "claude/secondary", displayRepresentation: "widget.claudeWeek"),
        .init(id: "claude/spend", displayRepresentation: "widget.spend")
    ]

    static func choices(_ service: WidgetService) -> [Self] {
        all.filter { service == .all || $0.id.hasPrefix(service.rawValue + "/") }
    }
}

struct MetricQuery: EntityQuery {
    @IntentParameterDependency<OverviewIntent>(\.$service) var intent
    func entities(for identifiers: [String]) async throws -> [WidgetMetric] {
        identifiers.compactMap { id in WidgetMetric.all.first { $0.id == id } }
    }
    func suggestedEntities() async throws -> [WidgetMetric] {
        WidgetMetric.choices(intent?.service ?? .all)
    }
}

struct CodexMetricQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetMetric] {
        try await MetricQuery().entities(for: identifiers)
    }
    func suggestedEntities() async throws -> [WidgetMetric] { WidgetMetric.choices(.codex) }
}

struct ClaudeMetricQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetMetric] {
        try await MetricQuery().entities(for: identifiers)
    }
    func suggestedEntities() async throws -> [WidgetMetric] { WidgetMetric.choices(.claude) }
}

extension WidgetLayout: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.layout"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "widget.auto", .bars: "widget.bars", .rings: "widget.rings", .numbers: "widget.numbers"
    ]
}
extension WidgetPalette: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.palette"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .blue: "widget.blue", .service: "widget.serviceColors", .accent: "widget.accent",
        .purple: "widget.purple", .green: "widget.green", .orange: "widget.orange", .mono: "widget.mono"
    ]
}
extension WidgetLabels: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.labels"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "widget.auto", .short: "widget.short", .full: "widget.full"
    ]
}
extension WidgetReset: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.reset"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .date: "widget.date", .countdown: "widget.countdown", .hidden: "widget.hidden"
    ]
}
extension WidgetChart: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.chart"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .bars: "widget.columns", .line: "widget.line", .hidden: "widget.hidden"
    ]
}
extension WidgetDays: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.days"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .week: "widget.7days", .fortnight: "widget.14days"
    ]
}
extension WidgetChartSource: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.source"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "widget.auto", .codex: "Codex", .claude: "Claude"
    ]
}
extension WidgetDestination: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widget.tap"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "widget.byRow", .cursor: "Cursor", .codex: "Codex", .claude: "Claude", .settings: "widget.settings"
    ]
}

struct WidgetTemplateEntity: AppEntity {
    let id: String
    let displayRepresentation: DisplayRepresentation
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "widgets.template"
    static var defaultQuery = WidgetTemplateQuery()

    init(_ template: WidgetTemplate) {
        id = template.id
        displayRepresentation = template.isDefault
            ? DisplayRepresentation(title: "widgets.main")
            : DisplayRepresentation(title: "\(template.name)")
    }
}

struct WidgetTemplateQuery: EntityQuery {
    var kind: WidgetService = .all

    private var choices: [WidgetTemplateEntity] {
        let saved = WidgetSnapshot.read(from: WidgetSnapshot.location)?.templates ?? []
        return WidgetTemplate.choices(for: kind, in: saved).map(WidgetTemplateEntity.init)
    }

    func entities(for identifiers: [String]) async throws -> [WidgetTemplateEntity] {
        // The default query can also restore links made by a dedicated widget.
        let saved = WidgetSnapshot.read(from: WidgetSnapshot.location)?.templates ?? []
        let available = WidgetService.allCases.flatMap { WidgetTemplate.choices(for: $0, in: saved) }
        return identifiers.compactMap { id in available.first { $0.id == id }.map(WidgetTemplateEntity.init) }
    }

    func suggestedEntities() async throws -> [WidgetTemplateEntity] { choices }
}

protocol UsageConfiguration: WidgetConfigurationIntent {
    static var kind: WidgetService { get }
    var template: WidgetTemplateEntity? { get }
    var design: WidgetDesign { get }
}

struct OverviewIntent: UsageConfiguration {
    static let kind = WidgetService.all
    @Parameter(title: "widgets.template", description: "widgets.templateHelp", query: WidgetTemplateQuery(kind: .all)) var template: WidgetTemplateEntity?
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.service", default: .all) var service: WidgetService
    @Parameter(title: "widget.focus", default: .automatic) var focus: WidgetFocus
    @Parameter(title: "widget.rows", description: "widget.rowsHelp", size: [
        .systemSmall: .init(min: 0, max: 3), .systemMedium: .init(min: 0, max: 5), .systemLarge: .init(min: 0, max: 6)
    ]) var rows: [WidgetMetric]?
    @Parameter(title: "widget.invert", description: "widget.invertHelp") var invert: [WidgetMetric]?
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
    @Parameter(title: "widget.layout", default: .automatic) var layout: WidgetLayout
    @Parameter(title: "widget.palette", default: .blue) var palette: WidgetPalette
    @Parameter(title: "widget.icons", default: true) var icons: Bool
    @Parameter(title: "widget.labels", default: .automatic) var labels: WidgetLabels
    @Parameter(title: "widget.bold", default: false) var bold: Bool
    @Parameter(title: "widget.reset", default: .date) var reset: WidgetReset
    @Parameter(title: "widget.warning", default: 80, inclusiveRange: (0, 100)) var warningAt: Int
    @Parameter(title: "widget.tap", default: .automatic) var destination: WidgetDestination
    @Parameter(title: "widget.title") var heading: String?
    @Parameter(title: "widget.chart", default: .bars) var chart: WidgetChart
    @Parameter(title: "widget.days", default: .fortnight) var days: WidgetDays
    @Parameter(title: "widget.source", default: .automatic) var source: WidgetChartSource

    static var parameterSummary: some ParameterSummary {
        When(\.$template, .hasAnyValue) {
            Summary { \.$template }
        } otherwise: {
            When(widgetFamily: .equalTo, .systemLarge) {
                Summary {
                    \.$template
                    \.$service
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$heading
                    \.$chart
                    \.$days
                    \.$source
                    \.$destination
                }
            } otherwise: {
                Summary {
                    \.$template
                    \.$service
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$destination
                }
            }
        }
    }

    var design: WidgetDesign {
        WidgetDesign(service: service, remaining: remaining,
                     preferred: focus == .automatic ? nil : focus.rawValue,
                     order: (rows ?? []).map(\.id), inverted: Set((invert ?? []).map(\.id)),
                     layout: layout, palette: palette, icons: icons, labels: labels,
                     bold: bold, reset: reset, warningAt: warningAt,
                     chart: chart, days: days, source: source,
                     destination: destination, title: heading)
    }
}

struct ServiceIntent: UsageConfiguration {
    static let kind = WidgetService.codex
    @Parameter(title: "widgets.template", description: "widgets.templateHelp", query: WidgetTemplateQuery(kind: .codex)) var template: WidgetTemplateEntity?
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.focus", default: .automatic) var focus: WidgetFocus
    @Parameter(title: "widget.rows", description: "widget.rowsHelp", size: .init(min: 0, max: 2), query: CodexMetricQuery()) var rows: [WidgetMetric]?
    @Parameter(title: "widget.invert", description: "widget.invertHelp", query: CodexMetricQuery()) var invert: [WidgetMetric]?
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
    @Parameter(title: "widget.layout", default: .automatic) var layout: WidgetLayout
    @Parameter(title: "widget.palette", default: .blue) var palette: WidgetPalette
    @Parameter(title: "widget.icons", default: true) var icons: Bool
    @Parameter(title: "widget.labels", default: .automatic) var labels: WidgetLabels
    @Parameter(title: "widget.bold", default: false) var bold: Bool
    @Parameter(title: "widget.reset", default: .date) var reset: WidgetReset
    @Parameter(title: "widget.warning", default: 80, inclusiveRange: (0, 100)) var warningAt: Int
    @Parameter(title: "widget.tap", default: .automatic) var destination: WidgetDestination
    @Parameter(title: "widget.title") var heading: String?
    @Parameter(title: "widget.chart", default: .bars) var chart: WidgetChart
    @Parameter(title: "widget.days", default: .fortnight) var days: WidgetDays

    static var parameterSummary: some ParameterSummary {
        When(\.$template, .hasAnyValue) {
            Summary { \.$template }
        } otherwise: {
            When(widgetFamily: .equalTo, .systemLarge) {
                Summary {
                    \.$template
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$heading
                    \.$chart
                    \.$days
                    \.$destination
                }
            } otherwise: {
                Summary {
                    \.$template
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$destination
                }
            }
        }
    }

    var design: WidgetDesign {
        WidgetDesign(service: .codex, remaining: remaining,
                     preferred: focus == .automatic ? nil : focus.rawValue,
                     order: (rows ?? []).map(\.id), inverted: Set((invert ?? []).map(\.id)),
                     layout: layout, palette: palette, icons: icons, labels: labels,
                     bold: bold, reset: reset, warningAt: warningAt,
                     chart: chart, days: days,
                     destination: destination, title: heading)
    }
}

struct ClaudeIntent: UsageConfiguration {
    static let kind = WidgetService.claude
    @Parameter(title: "widgets.template", description: "widgets.templateHelp", query: WidgetTemplateQuery(kind: .claude)) var template: WidgetTemplateEntity?
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.focus", default: .automatic) var focus: WidgetFocus
    @Parameter(title: "widget.rows", description: "widget.rowsHelp", size: .init(min: 0, max: 3), query: ClaudeMetricQuery()) var rows: [WidgetMetric]?
    @Parameter(title: "widget.invert", description: "widget.invertHelp", query: ClaudeMetricQuery()) var invert: [WidgetMetric]?
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
    @Parameter(title: "widget.layout", default: .automatic) var layout: WidgetLayout
    @Parameter(title: "widget.palette", default: .blue) var palette: WidgetPalette
    @Parameter(title: "widget.icons", default: true) var icons: Bool
    @Parameter(title: "widget.labels", default: .automatic) var labels: WidgetLabels
    @Parameter(title: "widget.bold", default: false) var bold: Bool
    @Parameter(title: "widget.reset", default: .date) var reset: WidgetReset
    @Parameter(title: "widget.warning", default: 80, inclusiveRange: (0, 100)) var warningAt: Int
    @Parameter(title: "widget.tap", default: .automatic) var destination: WidgetDestination
    @Parameter(title: "widget.title") var heading: String?
    @Parameter(title: "widget.chart", default: .bars) var chart: WidgetChart
    @Parameter(title: "widget.days", default: .fortnight) var days: WidgetDays

    static var parameterSummary: some ParameterSummary {
        When(\.$template, .hasAnyValue) {
            Summary { \.$template }
        } otherwise: {
            When(widgetFamily: .equalTo, .systemLarge) {
                Summary {
                    \.$template
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$heading
                    \.$chart
                    \.$days
                    \.$destination
                }
            } otherwise: {
                Summary {
                    \.$template
                    \.$focus
                    \.$rows
                    \.$remaining
                    \.$invert
                    \.$layout
                    \.$palette
                    \.$icons
                    \.$labels
                    \.$bold
                    \.$reset
                    \.$warningAt
                    \.$destination
                }
            }
        }
    }

    var design: WidgetDesign {
        WidgetDesign(service: .claude, remaining: remaining,
                     preferred: focus == .automatic ? nil : focus.rawValue,
                     order: (rows ?? []).map(\.id), inverted: Set((invert ?? []).map(\.id)),
                     layout: layout, palette: palette, icons: icons, labels: labels,
                     bold: bold, reset: reset, warningAt: warningAt,
                     chart: chart, days: days,
                     destination: destination, title: heading)
    }
}

struct CursorIntent: UsageConfiguration {
    static let kind = WidgetService.cursor
    @Parameter(title: "widgets.template", description: "widgets.templateHelp", query: WidgetTemplateQuery(kind: .cursor)) var template: WidgetTemplateEntity?
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
    @Parameter(title: "widget.layout", default: .automatic) var layout: WidgetLayout
    @Parameter(title: "widget.palette", default: .blue) var palette: WidgetPalette
    @Parameter(title: "widget.icons", default: true) var icons: Bool
    @Parameter(title: "widget.labels", default: .automatic) var labels: WidgetLabels
    @Parameter(title: "widget.bold", default: false) var bold: Bool
    @Parameter(title: "widget.reset", default: .date) var reset: WidgetReset
    @Parameter(title: "widget.warning", default: 80, inclusiveRange: (0, 100)) var warningAt: Int
    @Parameter(title: "widget.tap", default: .automatic) var destination: WidgetDestination

    static var parameterSummary: some ParameterSummary {
        When(\.$template, .hasAnyValue) {
            Summary { \.$template }
        } otherwise: {
            Summary {
                \.$template
                \.$remaining
                \.$layout
                \.$palette
                \.$icons
                \.$labels
                \.$bold
                \.$reset
                \.$warningAt
                \.$destination
            }
        }
    }

    var design: WidgetDesign {
        WidgetDesign(service: .cursor, remaining: remaining,
                     layout: layout, palette: palette, icons: icons, labels: labels,
                     bold: bold, reset: reset, warningAt: warningAt,
                     destination: destination)
    }
}
