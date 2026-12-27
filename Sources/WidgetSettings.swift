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

private enum WidgetTab: String, CaseIterable {
    case readings, appearance, graph, action, access
}

struct WidgetSettings: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var registry: ProviderRegistry
    @State private var kind: WidgetService = .all
    @State private var size: WidgetSize = .medium
    @State private var templateID = WidgetService.all.rawValue
    @State private var tab: WidgetTab = .readings
    @State private var name = ""
    @State private var naming = false
    @State private var renaming = false
    @State private var deleting = false

    private var choices: [WidgetTemplate] {
        WidgetTemplate.choices(for: kind, in: settings.widgets.templates)
    }

    private var template: WidgetTemplate {
        choices.first { $0.id == templateID } ?? choices[0]
    }

    private var design: Binding<WidgetDesign> {
        let current = template
        let key = size
        func latest() -> WidgetTemplate {
            settings.widgets.templates.first { $0.id == current.id } ?? current
        }
        return Binding(get: { latest()[key] }, set: { value in
            var updated = latest()
            updated[key] = value
            save(updated)
        })
    }

    private func save(_ value: WidgetTemplate) {
        if let index = settings.widgets.templates.firstIndex(where: { $0.id == value.id }) {
            settings.widgets.templates[index] = value
        } else {
            settings.widgets.templates.append(value)
        }
    }

    var body: some View {
        let snapshot = registry.widgetSnapshot(language: settings.language, options: settings.widgets)
        let fields = WidgetField.fields(in: registry, order: settings.widgets.order)
        VStack(spacing: 0) {
            if settings.widgets.sharing {
                HStack(spacing: 16) {
                    preview(snapshot)
                    controls
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                Picker(localized("settings.widgets"), selection: $tab) {
                    ForEach(WidgetTab.allCases, id: \.self) { item in
                        if item != .graph || kind != .cursor {
                            Text(localized("widgets." + item.rawValue)).tag(item)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .onChange(of: tab) { _, value in
                    if value == .graph { size = .large }
                }

                Form {
                    switch tab {
                    case .readings:
                        WidgetReadingsEditor(design: design, fields: fields, hidden: settings.widgets.hidden,
                                             kind: kind, size: size, snapshot: snapshot)
                    case .appearance, .graph, .action:
                        WidgetStyleEditor(design: design, tab: tab, size: size)
                    case .access:
                        WidgetAccessEditor(options: $settings.widgets, fields: fields)
                    }
                }
                .formStyle(.grouped)
                .toggleStyle(.switch)
                .id(tab)
            } else {
                Toggle(localized("privacy.sharing"), isOn: $settings.widgets.sharing)
                    .toggleStyle(.switch).padding(20)
                Spacer()
            }
        }
        .alert(localized(renaming ? "widgets.rename" : "widgets.duplicate"), isPresented: $naming) {
            TextField(localized("widgets.name"), text: $name)
            Button(localized("widgets.save")) {
                var value = renaming ? template : template.duplicate(named: trimmedName)
                value.name = trimmedName
                save(value)
                templateID = value.id
            }
            .disabled(!validName)
            Button(localized("alerts.cancel"), role: .cancel) {}
        } message: { Text(localized("widgets.nameHelp")) }
        .alert(localized("widgets.delete"), isPresented: $deleting) {
            Button(localized("widgets.delete"), role: .destructive) {
                let id = templateID
                templateID = kind.rawValue
                settings.widgets.templates.removeAll { $0.id == id && !$0.isDefault }
            }
            Button(localized("alerts.cancel"), role: .cancel) {}
        } message: { Text(localized("widgets.deleteHelp")) }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validName: Bool {
        !trimmedName.isEmpty && trimmedName.count <= 32 && !choices.contains { item in
            let label = item.isDefault ? localized("widgets.main") : item.name
            return label.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame && !(renaming && item.id == templateID)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker(localized("widgets.kind"), selection: $kind) {
                ForEach(WidgetService.allCases, id: \.self) { value in
                    Text(value.title).tag(value)
                }
            }
            .onChange(of: kind) { _, value in
                templateID = value.rawValue
                if value == .cursor {
                    if tab == .graph { tab = .readings }
                    if size == .large { size = .medium }
                }
            }
            Picker(localized("widgets.size"), selection: $size) {
                ForEach(WidgetSize.allCases, id: \.self) { value in
                    if value != .large || kind != .cursor {
                        Text(localized("widgets." + value.rawValue)).tag(value)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .onChange(of: size) { _, value in
                if tab == .graph && value != .large { tab = .readings }
            }
            HStack(spacing: 6) {
                Picker(localized("widgets.template"), selection: $templateID) {
                    ForEach(choices) { item in
                        Text(item.isDefault ? localized("widgets.main") : item.name).tag(item.id)
                    }
                }
                .frame(minWidth: 100, maxWidth: .infinity)
                .lineLimit(1)
                Button {
                    name = ""
                    renaming = false
                    naming = true
                } label: { Image(systemName: "plus") }
                .help(localized("widgets.duplicate"))
                .accessibilityLabel(localized("widgets.duplicate"))
                Menu {
                    Button(localized("widgets.rename")) {
                        name = template.name
                        renaming = true
                        naming = true
                    }.disabled(template.isDefault)
                    Button(localized("widgets.resetSize")) { design.wrappedValue = WidgetDesign(service: kind) }
                    Divider()
                    Button(localized("widgets.delete"), role: .destructive) { deleting = true }
                        .disabled(template.isDefault)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(localized("widgets.template"))
            }
            Text(localized(template.isDefault ? "widgets.mainHelp" : "widgets.customize"))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func preview(_ snapshot: WidgetSnapshot) -> some View {
        let family: WidgetFamily = size == .small ? .systemSmall : (size == .large ? .systemLarge : .systemMedium)
        let scale: CGFloat = size == .large ? 0.65 : (size == .medium ? 0.80 : 1)
        return UsageWidgetView(snapshot: snapshot, date: Date(), family: family, design: design.wrappedValue)
            .allowsHitTesting(false)
            .padding(14)
            .frame(width: size == .small ? 156 : 324, height: size == .large ? 342 : 156)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.quaternary))
            .scaleEffect(scale)
            .frame(width: 260, height: size == .large ? 224 : 156)
            .accessibilityLabel(localized("widgets.preview"))
    }
}

private struct WidgetReadingsEditor: View {
    @Binding var design: WidgetDesign
    let fields: [WidgetField]
    let hidden: Set<String>
    let kind: WidgetService
    let size: WidgetSize
    let snapshot: WidgetSnapshot

    private var allowed: [WidgetField] {
        fields.filter { !hidden.contains($0.id) && (design.service == .all || design.service.rawValue == $0.descriptor.id) }
    }

    private var automatic: Bool { design.order.isEmpty }

    var body: some View {
        let displayed = design.displayRows(in: snapshot, at: Date(), capacity: size.capacity)
        let selected = displayed.map(\.id)
        let missing = Set(displayed.filter { $0.reading == nil }.map(\.id))
        let rows = allowed.sorted {
            (selected.firstIndex(of: $0.id) ?? selected.count) < (selected.firstIndex(of: $1.id) ?? selected.count)
        }
        Section {
            if kind == .all {
                Picker(localized("widget.service"), selection: Binding(get: { design.service }, set: {
                    var updated = design
                    updated.service = $0
                    updated.order = []
                    updated.inverted = []
                    updated.source = .automatic
                    design = updated
                })) {
                    ForEach(WidgetService.allCases, id: \.self) { service in
                        Text(service == .all ? localized("widget.all") : service.title).tag(service)
                    }
                }
            }
            Toggle(localized("widget.remaining"), isOn: $design.remaining)
            if design.service != .cursor {
                Toggle(localized("widgets.autoRows"), isOn: Binding(get: { automatic }, set: { enabled in
                    design.order = enabled ? [] : (selected.isEmpty ? Array(allowed.prefix(size.capacity).map(\.id)) : selected)
                })).disabled(allowed.isEmpty)
                if automatic {
                    Picker(localized("widget.focus"), selection: $design.preferred) {
                        Text(localized("widget.auto")).tag(String?.none)
                        Text(localized("period.hours5")).tag(Optional("primary"))
                        Text(localized("limit.week")).tag(Optional("secondary"))
                    }
                }
            }
        }
        Section {
            ForEach(rows) { field in
                let enabled = selected.contains(field.id)
                HStack(spacing: 8) {
                    if design.service != .cursor {
                        Toggle(field.title, isOn: Binding(get: { enabled }, set: { on in
                            var updated = design
                            updated.order = on ? selected + [field.id] : selected.filter { $0 != field.id }
                            updated.inverted.formIntersection(updated.order)
                            design = updated
                        }))
                        .toggleStyle(.checkbox).labelsHidden()
                        .disabled(enabled ? selected.count == 1 : selected.count >= size.capacity)
                    }
                    ProviderIcons.menuIcon(for: field.descriptor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(field.title)
                        if missing.contains(field.id) {
                            Text(localized("unavailable")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if enabled {
                        Picker(field.title, selection: Binding(get: { design.remaining != design.inverted.contains(field.id) },
                                                               set: { remaining in
                            if remaining == design.remaining { design.inverted.remove(field.id) }
                            else { design.inverted.insert(field.id) }
                        })) {
                            Text(localized("widgets.used")).tag(false)
                            Text(localized("widgets.left")).tag(true)
                        }
                        .labelsHidden()
                        .frame(width: 110)
                        if selected.count > 1 {
                            WidgetMoveButtons(field: field, order: selected) { design.order = $0 }
                        }
                    }
                }
            }
            Text(localized("widgets.rowsHint", String(size.capacity)))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } header: {
            Text(localized("widget.rows"))
        }
    }
}

private struct WidgetMoveButtons: View {
    let field: WidgetField
    let order: [String]
    let move: ([String]) -> Void

    var body: some View {
        if let source = order.firstIndex(of: field.id) {
            ForEach([-1, 1], id: \.self) { offset in
                let title = localized(offset < 0 ? "menuBar.up" : "menuBar.down", field.title)
                Button {
                    var updated = order
                    updated.swapAt(source, source + offset)
                    move(updated)
                } label: {
                    Image(systemName: offset < 0 ? "chevron.up" : "chevron.down").frame(width: 16, height: 18)
                }
                .buttonStyle(.borderless)
                .disabled(!order.indices.contains(source + offset))
                .accessibilityLabel(title)
                .help(title)
            }
        }
    }
}

private struct WidgetAccessEditor: View {
    @Binding var options: WidgetOptions
    let fields: [WidgetField]
    @State private var target: String?

    var body: some View {
        let ids = fields.map(\.id)
        let selected = Set(ids).subtracting(options.hidden)
        Section {
            Text(localized("widgets.priority")).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
                    WidgetMoveButtons(field: field, order: ids) { options.order = $0 }
                    Toggle(field.title, isOn: Binding(
                        get: { selected.contains(field.id) },
                        set: { enabled in
                            if enabled { options.hidden.remove(field.id) }
                            else if selected.count > 1 { options.hidden.insert(field.id) }
                        }
                    ))
                    .labelsHidden()
                    .disabled(selected.count == 1 && selected.contains(field.id))
                }
                .contentShape(Rectangle())
                .background(target == field.id ? Color.accentColor.opacity(0.15) : Color.clear)
                .dropDestination(for: String.self) { values, _ in
                    guard let id = values.first, let from = ids.firstIndex(of: id) else { return false }
                    var order = ids
                    order.insert(order.remove(at: from), at: index)
                    options.order = order
                    return true
                } isTargeted: { hovering in
                    if hovering { target = field.id }
                    else if target == field.id { target = nil }
                }
            }
            Button(localized("widgets.reset")) {
                options.order = []
                options.hidden = WidgetOptions().hidden
            }
        }
    }
}

private struct WidgetStyleEditor: View {
    @Binding var design: WidgetDesign
    let tab: WidgetTab
    let size: WidgetSize

    var body: some View {
        switch tab {
        case .appearance:
            Section {
                if size == .large {
                    TextField(localized("widget.title"), text: Binding(get: { design.title ?? "" }, set: {
                        design.title = $0.isEmpty ? nil : String($0.prefix(64))
                    }), prompt: Text(design.service.title))
                }
                Picker(localized("widget.layout"), selection: $design.layout) {
                    Text(localized("widget.auto")).tag(WidgetLayout.automatic)
                    Text(localized("widget.bars")).tag(WidgetLayout.bars)
                    Text(localized("widget.rings")).tag(WidgetLayout.rings)
                    Text(localized("widget.numbers")).tag(WidgetLayout.numbers)
                }
                Picker(localized("widget.palette"), selection: $design.palette) {
                    ForEach(WidgetPalette.allCases, id: \.self) { value in
                        Text(localized(value == .service ? "widget.serviceColors" : "widget." + value.rawValue)).tag(value)
                    }
                }
                Picker(localized("widget.labels"), selection: $design.labels) {
                    Text(localized("widget.auto")).tag(WidgetLabels.automatic)
                    Text(localized("widget.short")).tag(WidgetLabels.short)
                    Text(localized("widget.full")).tag(WidgetLabels.full)
                }
                Toggle(localized("widget.icons"), isOn: $design.icons)
                Toggle(localized("widget.bold"), isOn: $design.bold)
                Picker(localized("widget.reset"), selection: $design.reset) {
                    ForEach(WidgetReset.allCases, id: \.self) { value in
                        Text(localized("widget." + value.rawValue)).tag(value)
                    }
                }
                Stepper(value: $design.warningAt, in: 0...100) {
                    HStack {
                        Text(localized("widget.warning"))
                        Spacer()
                        Text("\(design.warningAt)%").monospacedDigit()
                    }
                }
            }
        case .graph:
            Section {
                Picker(localized("widget.chart"), selection: $design.chart) {
                    Text(localized("widget.columns")).tag(WidgetChart.bars)
                    Text(localized("widget.line")).tag(WidgetChart.line)
                    Text(localized("widget.hidden")).tag(WidgetChart.hidden)
                }
                if design.chart != .hidden {
                    Picker(localized("widget.days"), selection: $design.days) {
                        Text(localized("widget.7days")).tag(WidgetDays.week)
                        Text(localized("widget.14days")).tag(WidgetDays.fortnight)
                    }
                    if design.service == .all {
                        Picker(localized("widget.source"), selection: $design.source) {
                            Text(localized("widget.auto")).tag(WidgetChartSource.automatic)
                            Text("Codex").tag(WidgetChartSource.codex)
                            Text("Claude").tag(WidgetChartSource.claude)
                        }
                    }
                }
                Text(localized("widgets.graphHelp")).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .action:
            Picker(localized("widget.tap"), selection: $design.destination) {
                Text(localized("widget.byRow")).tag(WidgetDestination.automatic)
                Text("Cursor").tag(WidgetDestination.cursor)
                Text("Codex").tag(WidgetDestination.codex)
                Text("Claude").tag(WidgetDestination.claude)
                Text(localized("widget.settings")).tag(WidgetDestination.settings)
            }
        default: EmptyView()
        }
    }
}
