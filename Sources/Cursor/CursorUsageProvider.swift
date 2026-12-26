import Foundation
import SwiftUI

@MainActor
extension CursorUsageStore: UsageProvider {
    var descriptor: ProviderDescriptor {
        ProviderDescriptor(
            id: "cursor",
            title: "Cursor",
            dashboard: URL(string: "https://cursor.com/dashboard")!,
            dashboardTitle: localized("menu.cursor"),
            iconName: "cursor",
            systemSymbol: "cursorarrow.rays",
            appName: "Cursor",
            colorIconName: nil
        )
    }

    var account: (plan: String, email: String)? { snapshot.map { ($0.planName, $0.email) } }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var errorIcon: String { "key.slash" }
    var errorTitle: String { localized("cursor.loadError") }
    var loadingTitle: String { localized("cursor.loading") }
    var loadingHint: String { localized("cursor.loadingHint") }
    var refreshHelp: String { localized("refresh.cursor") }

    var alertLimits: [UsageLimit] {
        guard let snapshot else { return [] }
        let title = snapshot.isGrokPool ? "Cursor · " + snapshot.limitTitle : snapshot.limitTitle
        return [UsageLimit(source: snapshot.isGrokPool ? "grok" : "cursor", account: snapshot.email,
                           title: title, used: snapshot.percent, reset: snapshot.resetAt,
                           observedAt: snapshot.updatedAt, weekly: snapshot.isGrokPool)]
    }

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(CursorUsagePanel(snapshot: snapshot, preferences: preferences))
    }

    func menuBarLimits(at now: Date) -> [MenuBarLimit] {
        MenuBarLimit.cursor(snapshot, at: now)
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot,
              let limit = WidgetSnapshot.Limit(snapshot.effectivePercent(now: Date()),
                                                reset: snapshot.resetAt, observed: snapshot.updatedAt) else {
            return nil
        }
        let title = snapshot.isGrokPool ? "Cursor · Grok" : descriptor.title
        return WidgetSnapshot.Provider(
            id: descriptor.id,
            title: title,
            icon: descriptor.iconName,
            symbol: descriptor.systemSymbol,
            gauges: [.init(id: "quota", title: snapshot.limitTitle, limit: limit)]
        )
    }
}
