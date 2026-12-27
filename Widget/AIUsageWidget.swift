import AppIntents
import SwiftUI
import WidgetKit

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

struct OverviewIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.service", default: .all) var service: WidgetService
    @Parameter(title: "widget.focus", default: .automatic) var focus: WidgetFocus
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
}

struct ServiceIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.focus", default: .automatic) var focus: WidgetFocus
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
}

struct CursorIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.configure"
    @Parameter(title: "widget.remaining", default: false) var remaining: Bool
}

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let service: WidgetService
    let focus: WidgetFocus
    let remaining: Bool
}

struct UsageTimeline<Intent: WidgetConfigurationIntent>: AppIntentTimelineProvider {
    let options: (Intent) -> (WidgetService, WidgetFocus, Bool)

    func placeholder(in context: Context) -> UsageEntry {
        entry(Intent(), snapshot: .example(language: .systemDefault, now: Date()), date: Date())
    }

    private func entry(_ configuration: Intent, snapshot: WidgetSnapshot, date: Date) -> UsageEntry {
        let (service, focus, remaining) = options(configuration)
        return UsageEntry(date: date, snapshot: snapshot, service: service, focus: focus, remaining: remaining)
    }

    private func read() -> WidgetSnapshot {
        WidgetSnapshot.read(from: WidgetSnapshot.location) ?? WidgetSnapshot(language: AppLanguage.systemDefault.rawValue)
    }

    func snapshot(for configuration: Intent, in context: Context) async -> UsageEntry {
        let now = Date()
        let snapshot: WidgetSnapshot = context.isPreview ? .example(language: .systemDefault, now: now) : read()
        return entry(configuration, snapshot: snapshot, date: now)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<UsageEntry> {
        let now = Date()
        let snapshot = read()
        let entries = ([now] + snapshot.boundaries(after: now)).map { entry(configuration, snapshot: snapshot, date: $0) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(900)))
    }
}

struct WidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        UsageWidgetView(snapshot: entry.snapshot, date: entry.date, family: family,
                        service: entry.service, remaining: entry.remaining,
                        preferred: entry.focus == .automatic ? nil : entry.focus.rawValue)
            .containerBackground(.background, for: .widget)
            .widgetURL(entry.service.url)
    }
}

struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetSnapshot.kind, intent: OverviewIntent.self,
                               provider: UsageTimeline<OverviewIntent> { ($0.service, $0.focus, $0.remaining) }) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("AI Usage")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct CursorWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AIUsageCursor", intent: CursorIntent.self,
                               provider: UsageTimeline<CursorIntent> { (.cursor, .automatic, $0.remaining) }) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("Cursor")
        .description("widget.cursor")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@MainActor
private func serviceWidget(_ service: WidgetService, kind: String, title: String) -> some WidgetConfiguration {
    AppIntentConfiguration(kind: kind, intent: ServiceIntent.self,
                           provider: UsageTimeline<ServiceIntent> { (service, $0.focus, $0.remaining) }) {
        WidgetContent(entry: $0)
    }
    .configurationDisplayName(Text(verbatim: title))
    .description("widget.serviceDescription")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
}

struct CodexWidget: Widget {
    var body: some WidgetConfiguration {
        serviceWidget(.codex, kind: "AIUsageCodex", title: "Codex")
    }
}

struct ClaudeWidget: Widget {
    var body: some WidgetConfiguration {
        serviceWidget(.claude, kind: "AIUsageClaude", title: "Claude")
    }
}

#if !PREVIEWS
@main
#endif
struct AIUsageWidgets: WidgetBundle {
    var body: some Widget {
        OverviewWidget()
        CursorWidget()
        CodexWidget()
        ClaudeWidget()
    }
}
