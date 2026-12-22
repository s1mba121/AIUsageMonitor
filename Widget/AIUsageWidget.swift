import SwiftUI
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot

    static func sample() -> UsageEntry {
        let now = Date()
        return UsageEntry(date: now, snapshot: WidgetSnapshot(
            language: AppLanguage.systemDefault.rawValue,
            cursor: .init(42, reset: now.addingTimeInterval(86400), observed: now),
            fiveHours: .init(64, reset: now.addingTimeInterval(4800), observed: now),
            week: .init(32, reset: now.addingTimeInterval(172800), observed: now)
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
