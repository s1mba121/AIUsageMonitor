import SwiftUI
import WidgetKit

struct WidgetField: Identifiable {
    let descriptor: ProviderDescriptor
    let limit: MenuBarLimit
    var id: String {
        switch limit.kind {
        case .quota: return descriptor.id + "/quota"
        case .fiveHour: return descriptor.id + "/primary"
        case .week: return descriptor.id + "/secondary"
        case .spend: return descriptor.id + "/spend"
        }
    }

    var title: String {
        if limit.kind == .quota { return limit.title }
        let name = limit.kind == .spend ? localized("menuBar.spend") : limit.title
        return descriptor.title + " · " + name
    }

    @MainActor static func fields(in registry: ProviderRegistry, order: [String]) -> [Self] {
        let now = Date()
        let fields = registry.providers.flatMap { provider in
            provider.menuBarLimits(at: now).map { Self(descriptor: provider.descriptor, limit: $0) }
        }
        return fields.sorted {
            (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count)
        }
    }
}

struct WidgetSettings: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var registry: ProviderRegistry
    @State private var target: String?
    @State private var family: WidgetFamily = .systemMedium
    @State private var service: WidgetService = .all
    @State private var remaining = false

    var body: some View {
        let fields = WidgetField.fields(in: registry, order: settings.widgets.order)
        let ids = fields.map(\.id)
        let selected = Set(ids).subtracting(settings.widgets.hidden)
        let snapshot = registry.widgetSnapshot(language: settings.language, options: settings.widgets)
        VStack(spacing: 0) {
            if settings.widgets.sharing {
                HStack(alignment: .center, spacing: 18) {
                    preview(snapshot)
                        .frame(width: 324)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(localized("widgets.preview")).font(.headline)
                        Picker(localized("widgets.preview"), selection: $family) {
                            Text(localized("widgets.small")).tag(WidgetFamily.systemSmall)
                            Text(localized("widgets.medium")).tag(WidgetFamily.systemMedium)
                            Text(localized("widgets.large")).tag(WidgetFamily.systemLarge)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        Picker(localized("widget.service"), selection: $service) {
                            ForEach(WidgetService.allCases, id: \.self) { value in
                                Text(value == .all ? localized("widget.all") : value.title).tag(value)
                            }
                        }
                        .labelsHidden()
                        Toggle(localized("widget.remaining"), isOn: $remaining)
                        Text(localized("widgets.customize"))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
            } else {
                Toggle(localized("privacy.sharing"), isOn: $settings.widgets.sharing)
                    .toggleStyle(.switch).padding(20)
            }
            Form {
                Section {
                    ForEach(Array(fields.enumerated()), id: \.element.id) { index, field in
                        HStack(spacing: 10) {
                            HStack {
                                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                                ProviderIcons.menuIcon(for: field.descriptor)
                                Text(field.title)
                            }
                            .contentShape(Rectangle())
                            .draggable(field.id)
                            .help(localized("menuBar.drag"))
                            Spacer()
                            moveButton(field, ids: ids, source: index, offset: -1)
                            moveButton(field, ids: ids, source: index, offset: 1)
                            Toggle(field.title, isOn: Binding(
                                get: { selected.contains(field.id) },
                                set: { enabled in
                                    if enabled { settings.widgets.hidden.remove(field.id) }
                                    else if selected.count > 1 { settings.widgets.hidden.insert(field.id) }
                                }
                            ))
                            .labelsHidden()
                            .disabled(selected.count == 1 && selected.contains(field.id))
                        }
                        .contentShape(Rectangle())
                        .background(target == field.id ? Color.accentColor.opacity(0.15) : Color.clear)
                        .dropDestination(for: String.self) { values, _ in
                            guard let id = values.first, let from = ids.firstIndex(of: id) else { return false }
                            move(ids, from: from, to: index)
                            return true
                        } isTargeted: { hovering in
                            if hovering { target = field.id }
                            else if target == field.id { target = nil }
                        }
                    }
                }
                HStack {
                    Text(localized("widgets.priority")).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(localized("widgets.reset")) {
                        settings.widgets = WidgetOptions(sharing: settings.widgets.sharing)
                    }
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
        }
    }

    private func preview(_ snapshot: WidgetSnapshot) -> some View {
        UsageWidgetView(snapshot: snapshot, date: Date(), family: family, design: WidgetDesign(service: service, remaining: remaining))
            .allowsHitTesting(false)
            .padding(14)
            .frame(width: family == .systemSmall ? 156 : 324, height: family == .systemLarge ? 342 : 156)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.quaternary))
    }

    private func moveButton(_ field: WidgetField, ids: [String], source: Int, offset: Int) -> some View {
        let title = localized(offset < 0 ? "menuBar.up" : "menuBar.down", field.title)
        return Button { move(ids, from: source, to: source + offset) } label: {
            Image(systemName: offset < 0 ? "chevron.up" : "chevron.down").frame(width: 16, height: 18)
        }
        .buttonStyle(.borderless)
        .disabled(!ids.indices.contains(source + offset))
        .accessibilityLabel(title)
        .help(title)
    }

    private func move(_ ids: [String], from: Int, to: Int) {
        guard from != to, ids.indices.contains(to) else { return }
        var order = ids
        order.insert(order.remove(at: from), at: to)
        settings.widgets.order = order
    }
}
