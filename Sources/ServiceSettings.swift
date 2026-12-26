import SwiftUI

struct ServiceSettings: View {
    @ObservedObject var registry: ProviderRegistry

    var body: some View {
        Form {
            ForEach(registry.providers.indices, id: \.self) { index in
                Section {
                    ServiceRow(provider: registry.providers[index])
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ServiceRow: View {
    let provider: any UsageProvider
    @ObservedObject private var settings = AppSettings.shared

    private var issue: String? { provider.errorMessage ?? provider.warningMessage }
    private var status: String {
        if provider.isLoading { return localized("refresh.progress") }
        if issue != nil { return localized("services.attention") }
        if !provider.hasUsageData { return localized("services.missing") }
        if provider.statusNote != nil { return localized("services.local") }
        return localized("services.connected")
    }

    var body: some View {
        let descriptor = provider.descriptor
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ProviderIcons.appIcon(for: descriptor, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(descriptor.title).font(.headline)
                        if let plan = provider.account?.plan, !plan.isEmpty, plan != descriptor.title {
                            Text(plan).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    if !settings.hideEmail, let email = provider.account?.email, !email.isEmpty {
                        Text(email).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    HStack(spacing: 5) {
                        Circle().fill(issue != nil ? Color.orange : provider.hasUsageData ? .green : .secondary)
                            .frame(width: 7, height: 7)
                        Text(status).font(.callout)
                    }
                    if let updated = provider.updatedAt {
                        Text(localized("refresh.updated", Format.time(updated)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
                Button { provider.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(provider.isLoading)
                    .help(provider.refreshHelp)
                    .accessibilityLabel(provider.refreshHelp)
            }
            if let issue {
                Text(issue).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !provider.hasUsageData && !provider.isLoading {
                Text(localized("services.connect." + provider.id))
                    .font(.callout).foregroundStyle(.secondary)
            }
            provider.connectionControls
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 5) {
                    if provider.hasUsageData {
                        Text(localized("services.source." + provider.id)).foregroundStyle(.secondary)
                    }
                    ForEach(provider.menuBarLimits(at: Date()), id: \.kind) { limit in
                        LabeledContent(limit.title, value: limit.used.map(Format.displayPercent) ?? "—")
                    }
                    if let observed = provider.widgetContribution()?.gauges.first?.limit.observed {
                        LabeledContent(localized("services.observed"), value: Format.resetDate(observed))
                    }
                }
                .font(.callout)
                .padding(.top, 4)
            } label: {
                HStack {
                    Text(localized("services.diagnostics"))
                    Spacer()
                    if let url = ProviderIcons.installedApp(for: descriptor)?.bundleURL {
                        Button(localized("services.open", descriptor.title)) { NSWorkspace.shared.open(url) }
                            .buttonStyle(.bordered)
                    }
                    Link(destination: descriptor.dashboard) {
                        Label(descriptor.dashboardTitle, systemImage: "arrow.up.right")
                    }
                }
                .font(.callout)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 3)
    }
}
