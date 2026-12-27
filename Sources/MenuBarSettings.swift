import SwiftUI

struct MenuBarSettings: View {
    @ObservedObject var settings: AppSettings
    let layout: MenuBarLayout
    @State private var dropTarget: String?

    var body: some View {
        Form {
            Section {
                Picker(localized("menuBar.mode"), selection: $settings.menuBar.mode) {
                    ForEach(MenuBarMode.allCases, id: \.self) { mode in
                        Text(localized("menuBar." + mode.rawValue)).tag(mode)
                    }
                }
                if settings.menuBar.mode == .compact || settings.menuBar.mode == .critical {
                    Text(localized(settings.menuBar.mode == .compact ? "menuBar.compactHint" : "menuBar.criticalHint"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if settings.menuBar.mode == .single {
                    Picker(localized("menuBar.service"), selection: Binding(
                        get: { layout.items.first?.id ?? "" },
                        set: { settings.menuBar.singleID = $0 }
                    )) {
                        ForEach(layout.visible) { service in
                            Text(service.descriptor.title).tag(service.id)
                        }
                    }
                }
            }

            Section(localized("menuBar.services")) {
                ForEach(layout.services) { service in
                    serviceRow(service)
                }
                Text(localized("menuBar.pausedHint")).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Toggle(localized("menu.showRemaining"), isOn: $settings.showRemaining)
                Toggle(localized("menuBar.rings"), isOn: $settings.menuBar.rings)
                Toggle(isOn: $settings.menuBar.colors) {
                    Text(localized("menuBar.colors"))
                    Text(localized("menuBar.thresholds"))
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }

    private func serviceRow(_ service: MenuBarService) -> some View {
        let enabled = layout.visible.contains { $0.id == service.id }
        let selected = Set(service.selected(in: settings.menuBar).map(\.kind))
        return HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.secondary)
                ProviderIcons.menuIcon(for: service.descriptor)
                Text(service.descriptor.title)
            }
            .contentShape(Rectangle())
            .draggable(service.id)
            .help(localized("menuBar.drag"))
            .frame(width: 132, alignment: .leading)
            if service.limits.count > 1 {
                ForEach(service.limits, id: \.kind) { limit in
                    let checked = selected.contains(limit.kind)
                    Toggle(limit.kind == .spend ? localized("menuBar.spend") : limit.title,
                           isOn: Binding(get: { checked }, set: { value in
                        var next = selected
                        if value { next.insert(limit.kind) } else { next.remove(limit.kind) }
                        if !next.isEmpty { settings.menuBar.limits[service.id] = next }
                    }))
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .disabled(!enabled || (checked && selected.count == 1))
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                moveButton(service, by: -1)
                moveButton(service, by: 1)
            }
            .buttonStyle(.borderless)
            Toggle(service.descriptor.title, isOn: Binding(
                get: { enabled },
                set: { value in
                    // Repair an old preference that hid every registered provider.
                    if let first = layout.visible.first, !settings.showsProvider(first.id) {
                        settings.setShowsProvider(first.id, true)
                    }
                    settings.setShowsProvider(service.id, value)
                }
            ))
            .labelsHidden()
            .disabled(enabled && layout.visible.count == 1)
        }
        .background(dropTarget == service.id ? Color.accentColor.opacity(0.15) : Color.clear)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let order = layout.moving(id, to: service.id) else { return false }
            settings.menuBar.order = order
            return true
        } isTargeted: { hovering in
            if hovering { dropTarget = service.id }
            else if dropTarget == service.id { dropTarget = nil }
        }
    }

    private func moveButton(_ service: MenuBarService, by offset: Int) -> some View {
        let index = (layout.services.firstIndex { $0.id == service.id } ?? 0) + offset
        let title = localized(offset < 0 ? "menuBar.up" : "menuBar.down", service.descriptor.title)
        return Button {
            guard layout.services.indices.contains(index),
                  let order = layout.moving(service.id, to: layout.services[index].id) else { return }
            settings.menuBar.order = order
        } label: {
            Image(systemName: offset < 0 ? "chevron.up" : "chevron.down")
                .frame(width: 16, height: 20)
                .contentShape(Rectangle())
        }
        .disabled(!layout.services.indices.contains(index))
        .accessibilityLabel(title)
        .help(title)
    }
}
