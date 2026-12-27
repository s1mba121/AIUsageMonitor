import AppIntents
import SwiftUI
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let design: WidgetDesign
}

struct UsageTimeline<Intent: WidgetConfigurationIntent>: AppIntentTimelineProvider {
    let options: (Intent) -> WidgetDesign

    func placeholder(in context: Context) -> UsageEntry {
        entry(Intent(), snapshot: .example(language: .systemDefault, now: Date()), date: Date())
    }

    private func entry(_ configuration: Intent, snapshot: WidgetSnapshot, date: Date) -> UsageEntry {
        UsageEntry(date: date, snapshot: snapshot, design: options(configuration))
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
        UsageWidgetView(snapshot: entry.snapshot, date: entry.date, family: family, design: entry.design)
            .containerBackground(.background, for: .widget)
            .widgetURL(entry.design.url(for: entry.design.service))
    }
}

struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetSnapshot.kind, intent: OverviewIntent.self,
                               provider: UsageTimeline<OverviewIntent> { $0.design }) {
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
                               provider: UsageTimeline<CursorIntent> { $0.design }) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("Cursor")
        .description("widget.cursor")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct CodexWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AIUsageCodex", intent: ServiceIntent.self,
                               provider: UsageTimeline<ServiceIntent> { $0.design }) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("Codex")
        .description("widget.serviceDescription")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct ClaudeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AIUsageClaude", intent: ClaudeIntent.self,
                               provider: UsageTimeline<ClaudeIntent> { $0.design }) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("Claude")
        .description("widget.serviceDescription")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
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
