import AppKit
import SwiftUI

enum WidgetTests {
    static func checkSnapshot() throws {
        let now = Date()
        let reset = now.addingTimeInterval(600)
        let limit = WidgetSnapshot.Limit(99.9, reset: reset, observed: now)!
        precondition(limit.percent == 99 && limit.isCurrent(at: now) && !limit.isCurrent(at: reset))
        precondition(WidgetSnapshot.Limit(.nan, reset: nil, observed: now) == nil)
        precondition(WidgetSnapshot.Limit(103, reset: nil, observed: now)?.percent == 100)
        let weekly = WidgetSnapshot.Limit(45, reset: nil, observed: now)!
        precondition(!weekly.isCurrent(at: now.addingTimeInterval(3600)))
        let data = WidgetSnapshot(language: "ru", cursor: limit, fiveHours: limit, week: weekly)
        precondition(data.boundaries(after: now) == [reset, weekly.expiry])
        precondition(data.boundaries(after: reset) == [weekly.expiry])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url)
        precondition(WidgetSnapshot.read(from: url) == data)
        var changed = data
        changed.week = .init(45, reset: nil, observed: now.addingTimeInterval(60))
        precondition(!changed.needsReload(comparedTo: data, now: now))
        precondition(changed.needsReload(comparedTo: data, now: weekly.expiry))
        changed.language = "en"
        precondition(changed.needsReload(comparedTo: data, now: now))
        changed = data
        changed.cursor = nil
        precondition(changed.needsReload(comparedTo: data, now: now))
        try Data("invalid".utf8).write(to: url)
        precondition(WidgetSnapshot.read(from: url) == nil)
        print("Passed widget snapshot checks")
    }

    @MainActor static func render() throws {
        let now = Date()
        for language in AppLanguage.allCases {
            for compact in [true, false] {
                for (theme, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    for empty in [true, false] {
                        var data = WidgetSnapshot(language: language.rawValue)
                        if !empty {
                            data.cursor = .init(42, reset: now.addingTimeInterval(90000), observed: now)
                            data.fiveHours = .init(83, reset: now.addingTimeInterval(3600), observed: now)
                            data.week = .init(36, reset: now.addingTimeInterval(340000), observed: now)
                        }
                        let view = UsageWidgetView(snapshot: data, date: now, compact: compact)
                            .padding(16).frame(width: compact ? 158 : 338, height: 158)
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
                        let file = "build/\(language.rawValue)-widget-\(compact ? "small" : "medium")-\(theme)\(empty ? "-empty" : "").png"
                        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
                    }
                }
            }
        }
    }
}
