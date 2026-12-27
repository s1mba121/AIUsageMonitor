import AppKit
import SwiftUI
import WidgetKit

enum WidgetTests {
    static func checkSnapshot() throws {
        let custom = OverviewIntent()
        let other = OverviewIntent()
        custom.service = .claude
        custom.focus = .secondary
        custom.remaining = true
        precondition(custom.service == .claude && custom.focus == .secondary && custom.remaining)
        precondition(other.service == .all && other.focus == .automatic && !other.remaining)
        let dedicated = ServiceIntent()
        precondition(dedicated.focus == .automatic && !dedicated.remaining && !CursorIntent().remaining)

        let now = Date()
        let reset = now.addingTimeInterval(600)
        let limit = WidgetSnapshot.Limit(99.9, reset: reset, observed: now)!
        precondition(limit.percent == 99 && limit.isCurrent(at: now) && !limit.isCurrent(at: reset))
        precondition(WidgetSnapshot.Limit(.nan, reset: nil, observed: now) == nil)
        precondition(WidgetSnapshot.Limit(103, reset: nil, observed: now)?.percent == 100)
        let weekly = WidgetSnapshot.Limit(45, reset: nil, observed: now)!
        precondition(!weekly.isCurrent(at: now.addingTimeInterval(3600)))
        let data = WidgetSnapshot(language: "ru", providers: [
            .init(id: "cursor", title: "Cursor", icon: "cursor", symbol: "cursorarrow.rays",
                  gauges: [.init(id: "quota", title: "Quota", limit: limit)]),
            .init(id: "codex", title: "Codex", icon: "codex",
                  symbol: "chevron.left.forwardslash.chevron.right",
                  gauges: [.init(id: "primary", title: "5 hours", limit: limit),
                           .init(id: "secondary", title: "Week", limit: weekly)])
        ])
        precondition(data.boundaries(after: now) == [reset, weekly.expiry])
        precondition(data.boundaries(after: reset) == [weekly.expiry])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url)
        precondition(WidgetSnapshot.read(from: url) == data)

        var reordered = data
        reordered.order = ["codex/secondary", "cursor/quota", "codex/primary"]
        try reordered.write(to: url)
        precondition(WidgetSnapshot.read(from: url)?.readings(at: now).map(\.id) == reordered.order)
        precondition(reordered.needsReload(comparedTo: data, now: now))
        precondition(reordered.readings(at: reset).map(\.id) == ["codex/secondary"])

        let suite = "aiusage.widget-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        precondition(WidgetOptions.load(from: defaults) == WidgetOptions())
        let options = WidgetOptions(order: reordered.order, hidden: [], sharing: false)
        options.save(to: defaults)
        precondition(WidgetOptions.load(from: defaults) == options)

        var main = WidgetTemplate(kind: .all)
        main[.medium] = WidgetDesign(service: .claude, remaining: true, order: ["claude/primary"], layout: .rings)
        main[.large].days = .week
        var copy = main.duplicate(named: "Work")
        copy[.medium].palette = .green
        copy[.medium].destination = .settings
        precondition(copy.id != main.id && copy[.large] == main[.large])
        let link = WidgetTemplateEntity(copy)
        copy.name = "Renamed"
        var codex = WidgetTemplate(kind: .codex)
        codex[.medium].layout = .numbers
        let saved = [main, copy, codex]
        precondition(WidgetTemplate.choices(for: .codex, in: saved) == [codex])
        precondition(WidgetTemplate.choices(for: .all, in: saved) == [main, copy])
        let standard = OverviewIntent()
        precondition(WidgetTemplate.resolve(in: saved, kind: .all, size: .medium,
                                            id: nil, local: standard.design) == main[.medium])
        precondition(WidgetTemplate.resolve(in: saved, kind: .all, size: .small,
                                            id: nil, local: standard.design) == WidgetDesign())
        precondition(WidgetTemplate.resolve(in: saved, kind: .all, size: .medium,
                                            id: nil, local: custom.design) == custom.design)
        custom.template = link
        precondition(WidgetTemplate.resolve(in: saved, kind: .all, size: .medium,
                                            id: custom.template?.id, local: custom.design) == copy[.medium])
        precondition(WidgetTemplate.resolve(in: [main], kind: .all, size: .medium,
                                            id: link.id, local: custom.design) == main[.medium])
        precondition(WidgetTemplate.resolve(in: saved, kind: .codex, size: .medium,
                                            id: link.id, local: dedicated.design) == codex[.medium])
        WidgetOptions(templates: saved).save(to: defaults)
        precondition(WidgetOptions.load(from: defaults).templates == saved)
        var shared = data
        shared.templates = saved
        shared.fieldTitles = ["cursor/quota": "Cursor / Grok"]
        precondition(shared.needsReload(comparedTo: data, now: now))
        try shared.write(to: url)
        precondition(WidgetSnapshot.read(from: url) == shared)
        let invalid = Data(#"{"language":"ru","providers":[],"templates":[{"id":"unknown"}]}"#.utf8)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: invalid)
        precondition(decoded.templates.isEmpty && decoded.language == "ru")

        var changed = data
        changed.providers[1].gauges[1].limit = .init(45, reset: nil, observed: now.addingTimeInterval(60))!
        precondition(!changed.needsReload(comparedTo: data, now: now))
        precondition(changed.needsReload(comparedTo: data, now: weekly.expiry))
        changed.language = "en"
        precondition(changed.needsReload(comparedTo: data, now: now))
        changed = data
        changed.providers[0].gauges = []
        precondition(changed.needsReload(comparedTo: data, now: now))
        changed = data
        changed.providers.append(.init(id: "third", title: "Third", icon: nil, symbol: "sparkles",
                                       gauges: [.init(id: "quota", title: "Quota", limit: limit)]))
        precondition(changed.needsReload(comparedTo: data, now: now))
        precondition(changed.providers.count == 3)
        changed.providers[2] = .init(id: "claude", title: "Claude", icon: nil, symbol: nil,
            gauges: [.init(id: "primary", title: "5h", limit: limit),
                     .init(id: "secondary", title: "Week", limit: weekly),
                     .init(id: "spend", title: "Spend", limit: weekly)])
        let small = changed.visibleReadings(at: now, service: .all, capacity: 3)
        precondition(small.map(\.id) == ["cursor/quota", "codex/primary", "claude/primary"])
        precondition(changed.visibleReadings(at: now, service: .all, capacity: 6).count == 6)
        precondition(changed.visibleReadings(at: now, service: .claude, preferred: "secondary",
                                            capacity: 3).map(\.id) == ["claude/secondary", "claude/primary", "claude/spend"])
        precondition(changed.visibleReadings(at: reset, service: .cursor, capacity: 3).isEmpty)
        precondition(changed.visibleReadings(at: reset, service: .codex, capacity: 3).count == 1)
        precondition(weekly.percent(remaining: true) == 55 && weekly.percent(remaining: false) == 45)
        for service in WidgetService.allCases { precondition(WidgetService(url: service.url) == service) }
        for invalid in ["aiusage://usage/other", "aiusage://usage/codex?foo", "https://usage/claude"] {
            precondition(WidgetService(url: URL(string: invalid)!) == nil)
        }
        let overview = OverviewIntent()
        let metrics = WidgetMetric.all
        overview.rows = [metrics[2], metrics[1], metrics[4], metrics[1]]
        overview.invert = [metrics[2]]
        overview.layout = .numbers
        overview.palette = .purple
        overview.destination = .settings
        let manual = overview.design
        let chosen = manual.displayRows(in: changed, at: now, capacity: 3)
        precondition(chosen.map(\.id) == ["codex/secondary", "codex/primary", "claude/secondary"])
        precondition(manual.showsRemaining(chosen[0].reading!) && !manual.showsRemaining(chosen[1].reading!))
        precondition(manual.displayRows(in: changed, at: reset, capacity: 3).map(\.id) == ["codex/secondary", "claude/secondary"])
        precondition(manual.layout == .numbers && manual.palette == .purple)
        precondition(manual.url(for: .codex) == WidgetService.settingsURL)
        precondition(other.design.url(for: .claude) == WidgetService.claude.url)
        precondition(other.design.layout == .automatic && other.design.order.isEmpty)
        precondition(WidgetMetric.choices(.codex).count == 2 && WidgetMetric.choices(.claude).count == 3)
        precondition(dedicated.design.service == .codex && ClaudeIntent().design.service == .claude)
        precondition(CursorIntent().design.service == .cursor)
        let example = WidgetSnapshot.example(language: .english, now: now)
        overview.chart = .line
        overview.days = .week
        overview.source = .claude
        let weeklyDesign = overview.design
        let series = weeklyDesign.activity(for: weeklyDesign.displayRows(in: example, at: now, capacity: 6).compactMap(\.reading))
        precondition(series.map(\.id) == ["claude"] && series.first?.activity?.count == 7)
        overview.chart = .hidden
        precondition(overview.design.activity(for: example.readings(at: now)).isEmpty)
        overview.service = .cursor
        precondition(overview.design.displayRows(in: example, at: now, capacity: 3).isEmpty)
        let levels = WidgetSnapshot.Provider.activityLevels([0, 1, 150, 300])
        precondition(levels == [0, 1, 50, 100])
        precondition(WidgetSnapshot.Provider.activityLevels([0, 0]) == nil)
        let previous = changed
        changed.providers[2].activity = levels
        precondition(changed.needsReload(comparedTo: previous, now: now))
        try changed.write(to: url)
        precondition(WidgetSnapshot.read(from: url) == changed)
        precondition(changed.currentProviders(at: now).last?.activity == levels)
        let v2 = Data(#"{"version":2,"language":"en","providers":[{"id":"codex","title":"Codex","gauges":[]}]}"#.utf8)
        let old = try JSONDecoder().decode(WidgetSnapshot.self, from: v2)
        precondition(old.version == 2 && old.providers[0].activity == nil)

        let legacy = """
        {"language":"en","cursor":{"percent":42,"observed":0,"reset":600},"fiveHours":{"percent":64,"observed":0},"week":{"percent":32,"observed":0}}
        """
        let migrated = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(legacy.utf8))
        precondition(migrated.version == 1 && migrated.providers.map(\.id) == ["cursor", "codex"])
        precondition(migrated.providers[1].gauges.map(\.id) == ["primary", "secondary"])
        try Data("invalid".utf8).write(to: url)
        precondition(WidgetSnapshot.read(from: url) == nil)
        print("Passed widget snapshot checks")
    }

    @MainActor static func checkSelection(registry: ProviderRegistry, language: AppLanguage, now: Date) {
        let options = WidgetOptions(order: ["claude/secondary", "codex/primary", "claude/spend"],
                                    hidden: ["cursor/quota", "claude/primary", "codex/secondary"])
        let fields = WidgetField.fields(in: registry, order: options.order)
        precondition(fields.count == 6 && fields.prefix(3).map(\.id) == options.order)
        let data = registry.widgetSnapshot(language: language, options: options)
        precondition(data.readings(at: now).map(\.id) == options.order)
        precondition(data.providers.count == 2 && data.hasReadings)
        let template = WidgetTemplate(kind: .all)
        let shared = registry.widgetSnapshot(language: language, options: WidgetOptions(templates: [template]))
        precondition(shared.templates == [template])
        let off = registry.widgetSnapshot(language: language, options: WidgetOptions(sharing: false, templates: [template]))
        precondition(off.providers.isEmpty && off.order.isEmpty && off.templates.isEmpty)
        let initial = registry.widgetSnapshot(language: language, options: WidgetOptions())
        let order = ["cursor/quota", "codex/primary", "codex/secondary"]
        let manual = WidgetDesign(order: order, inverted: ["cursor/quota"])
        var missing = initial
        missing.providers.removeAll { $0.id == "cursor" }
        precondition(manual.displayRows(in: missing, at: now, capacity: 5).map(\.id) == order,
                     "Keep Cursor ahead of both Codex rows when the selected quota is unavailable")
        let placeholder = manual.displayRows(in: missing, at: now, capacity: 5)[0]
        precondition(placeholder.reading == nil && placeholder.service == .cursor && placeholder.title == "Cursor / Grok")
        let restored = manual.displayRows(in: initial, at: now, capacity: 5)[0].reading!
        precondition(restored.id == order[0] && manual.showsRemaining(restored))
        let expired = manual.displayRows(in: initial, at: now.addingTimeInterval(3601), capacity: 5)
        precondition(expired.map(\.id) == order && expired.allSatisfy { $0.reading == nil })
        precondition(manual.displayRows(in: off, at: now, capacity: 5).isEmpty)
        precondition(manual.displayRows(in: data, at: now, capacity: 5).map(\.id) == ["codex/primary"])
        precondition(!WidgetDesign().displayRows(in: missing, at: now, capacity: 5).contains { $0.id == order[0] })
        precondition(initial.readings(at: now).count == 5)
        precondition(initial.providers.compactMap(\.activity).map(\.count) == [14, 14])
        precondition(initial.visibleReadings(at: now, service: .all, capacity: 3).map(\.provider.id)
                     == ["cursor", "codex", "claude"])
    }

    @MainActor static func render() throws {
        let now = Date()
        for language in AppLanguage.allCases {
            for (family, size) in [(WidgetFamily.systemSmall, "small"), (.systemMedium, "medium"), (.systemLarge, "large")] {
                for (theme, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    let cases: [(WidgetService, Bool, String)] = [
                        (.all, false, ""), (.all, true, "-remaining"), (.all, false, "-empty"),
                        (.claude, true, "-claude"), (.cursor, false, "-cursor"), (.codex, false, "-codex"),
                        (.all, false, "-rings"), (.all, false, "-numbers"), (.all, false, "-custom"),
                        (.all, false, "-missing-cursor")
                    ]
                    for (service, remaining, suffix) in cases {
                        var data = suffix == "-empty" ? WidgetSnapshot(language: language.rawValue)
                                                     : .example(language: language, now: now)
                        var design = WidgetDesign(service: service, remaining: remaining)
                        switch suffix {
                        case "-missing-cursor":
                            data.providers.removeAll { $0.id == "cursor" }
                            data.fieldTitles = ["cursor/quota": "Cursor / Grok"]
                            design.order = ["cursor/quota", "codex/primary", "codex/secondary"]
                            design.inverted = ["cursor/quota"]
                        case "-rings":
                            design.layout = .rings
                            design.palette = .service
                            design.chart = .line
                            design.days = .week
                            design.reset = .countdown
                        case "-numbers":
                            design.layout = .numbers
                            design.bold = true
                            design.icons = false
                            design.palette = .purple
                            design.reset = .hidden
                            design.chart = .hidden
                        case "-custom":
                            design.layout = .bars
                            design.order = ["codex/primary", "codex/secondary", "claude/secondary"]
                            design.inverted = ["codex/secondary"]
                            design.palette = .service
                            design.bold = true
                            design.chart = .line
                            design.source = .codex
                            design.days = .week
                            design.reset = .countdown
                            design.title = language == .russian ? "Работа" : "Work"
                        default: break
                        }
                        let view = UsageWidgetView(snapshot: data, date: now, family: family, design: design)
                            .padding(16).frame(width: family == .systemSmall ? 158 : 338,
                                               height: family == .systemLarge ? 354 : 158)
                            .background(Color(nsColor: .windowBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        let host = NSHostingView(rootView: view)
                        let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
                        window.appearance = NSAppearance(named: name)
                        window.contentView = host
                        window.setContentSize(host.fittingSize)
                        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                        host.layoutSubtreeIfNeeded()
                        let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let file = "build/\(language.rawValue)-widget-\(size)-\(theme)\(suffix)-refactor.png"
                        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
                    }
                }
            }
        }
    }
}
