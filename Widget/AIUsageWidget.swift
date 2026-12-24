import SwiftUI
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot

    static func sample() -> UsageEntry {
        let now = Date()
        let cursor = WidgetSnapshot.Limit(42, reset: now.addingTimeInterval(86400), observed: now)!
        let primary = WidgetSnapshot.Limit(64, reset: now.addingTimeInterval(4800), observed: now)!
        let weekly = WidgetSnapshot.Limit(32, reset: now.addingTimeInterval(172800), observed: now)!
        return UsageEntry(date: now, snapshot: WidgetSnapshot(
            language: AppLanguage.systemDefault.rawValue,
            providers: [
                .init(id: "cursor", title: "Cursor", icon: "cursor", symbol: "cursorarrow.rays",
                      gauges: [.init(id: "quota", title: "Quota", limit: cursor)]),
                .init(id: "codex", title: "Codex", icon: "codex",
                      symbol: "chevron.left.forwardslash.chevron.right",
                      gauges: [.init(id: "primary", title: "5 hours", limit: primary),
                               .init(id: "secondary", title: "Week", limit: weekly)])
            ]
        ))
    }
}

struct UsageProvider: TimelineProvider {
    private func read() -> WidgetSnapshot {
        WidgetSnapshot.read(from: WidgetSnapshot.location) ?? WidgetSnapshot(language: AppLanguage.systemDefault.rawValue)
    }

    func placeholder(in context: Context) -> UsageEntry { .sample() }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(context.isPreview ? .sample() : UsageEntry(date: Date(), snapshot: read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let now = Date()
        let snapshot = read()
        let entries = ([now] + snapshot.boundaries(after: now)).map { UsageEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(900))))
    }
}

struct WidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        UsageWidgetView(snapshot: entry.snapshot, date: entry.date, compact: family == .systemSmall)
            .containerBackground(.background, for: .widget)
            .widgetURL(URL(string: "aiusage://usage"))
    }
}

@main
struct AIUsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: UsageProvider()) { entry in
            WidgetContent(entry: entry)
        }
        .configurationDisplayName("AI Usage")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
