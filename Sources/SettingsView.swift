import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, services, menuBar, notifications, widgets, privacy, about

    var id: String { rawValue }
    var title: String { localized("settings." + rawValue) }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .services: return "person.2.fill"
        case .menuBar: return "menubar.rectangle"
        case .notifications: return "bell.fill"
        case .widgets: return "rectangle.grid.2x2.fill"
        case .privacy: return "hand.raised.fill"
        case .about: return "info.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .services: return .blue
        case .menuBar: return .indigo
        case .notifications: return .red
        case .widgets: return .orange
        case .privacy: return .teal
        case .about: return .blue
        }
    }
}

final class SettingsNavigation: ObservableObject {
    @Published var pane: SettingsPane
    init(_ pane: SettingsPane = .general) { self.pane = pane }
}

struct SettingsView: View {
    @Environment(\.controlActiveState) private var activeState
    @ObservedObject var navigation: SettingsNavigation
    let bundle: Bundle
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var registry = ProviderRegistry.shared

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    Image(nsImage: bundle.url(forResource: "AppIcon", withExtension: "icns")
                        .flatMap(NSImage.init(contentsOf:)) ?? NSApp.applicationIconImage)
                        .resizable().frame(width: 38, height: 38)
                        .accessibilityHidden(true)
                    Text("AI Usage").font(.title3.bold())
                }
                .padding(.leading, 14)
                .padding(.top, 16)

                List(SettingsPane.allCases, selection: $navigation.pane) { pane in
                    HStack(spacing: 9) {
                        Image(systemName: pane.symbol)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 23, height: 23)
                            .background(pane.color.gradient, in: RoundedRectangle(cornerRadius: 6))
                            .accessibilityHidden(true)
                        Text(pane.title)
                            .foregroundStyle(navigation.pane == pane && activeState != .inactive
                                             ? Color(nsColor: .alternateSelectedControlTextColor) : Color(nsColor: .labelColor))
                            .lineLimit(1)
                    }
                    .padding(.vertical, 4)
                    .tag(pane)
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            .frame(width: 224)
            .background(.regularMaterial)

            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(navigation.pane.title)
                    .font(.title2.bold())
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 6)
                    .accessibilityAddTraits(.isHeader)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scrollContentBackground(.hidden)
                    .id(navigation.pane)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 774, idealWidth: 808, minHeight: 560, idealHeight: 590)
        .background(Color(nsColor: .windowBackgroundColor))
        .id(settings.language)
    }

    @ViewBuilder private var detail: some View {
        switch navigation.pane {
        case .general: GeneralSettings()
        case .services: ServiceSettings(registry: registry)
        case .menuBar:
            let layout = registry.menuBarLayout(settings: settings)
            VStack(spacing: 0) {
                MenuBarPreview(items: layout.items)
                    .fixedSize()
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .accessibilityLabel(localized("menuBar.preview"))
                MenuBarSettings(settings: settings, layout: layout)
            }
        case .notifications: AlertSettings(alerts: .shared, registry: registry)
        case .widgets: WidgetSettings(settings: settings, registry: registry)
        case .privacy: PrivacySettings(settings: settings)
        case .about: AboutView(bundle: bundle)
        }
    }
}

private struct GeneralSettings: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = Updates.shared
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section(localized("settings.appearance")) {
                HStack(spacing: 22) {
                    ForEach(AppTheme.allCases, id: \.self) { theme in
                        Button { settings.theme = theme } label: {
                            VStack(spacing: 8) {
                                ThemeSample(theme: theme)
                                    .padding(3)
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(settings.theme == theme ? Color.accentColor : .clear, lineWidth: 2))
                                Text(localized("theme." + theme.rawValue))
                                    .font(.callout)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(settings.theme == theme ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                Picker(localized("language"), selection: $settings.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { language in
                        Text(language.name).tag(language)
                    }
                }
            }

            Section {
                Toggle(localized("menu.launch"), isOn: launchBinding)
                Picker(localized("menu.interval"), selection: $settings.refreshInterval) {
                    Text(localized("menu.seconds30")).tag(TimeInterval(30))
                    Text(localized("menu.minute")).tag(TimeInterval(60))
                    Text(localized("menu.minutes5")).tag(TimeInterval(300))
                }
            }

            Section(localized("settings.updates")) {
                Toggle(localized("updates.auto"), isOn: Binding(get: { updates.automatic }, set: updates.setAutomatic))
                Button(localized("updates.check")) { updates.checkNow() }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            launchAtLogin = LoginItem.isEnabled
        }
        .alert(localized("menu.launch"), isPresented: Binding(
            get: { loginError != nil }, set: { if !$0 { loginError = nil } }
        )) {
            Button("OK") { loginError = nil }
        } message: {
            Text(localized("menu.launchError", loginError ?? ""))
        }
    }

    private var launchBinding: Binding<Bool> {
        Binding(get: { launchAtLogin }, set: { enabled in
            do {
                try LoginItem.set(enabled)
            } catch {
                loginError = error.localizedDescription
            }
            launchAtLogin = LoginItem.isEnabled
        })
    }
}

private struct ThemeSample: View {
    let theme: AppTheme

    var body: some View {
        ZStack {
            sample(dark: theme == .dark)
            if theme == .system {
                sample(dark: true).mask(alignment: .trailing) { Rectangle().frame(width: 52) }
            }
        }
        .frame(width: 104, height: 66)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityHidden(true)
    }

    private func sample(dark: Bool) -> some View {
        let ink = dark ? Color.white : Color.black
        return ZStack {
            LinearGradient(colors: dark ? [.indigo, .black] : [.cyan, .indigo],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 0) {
                VStack(spacing: 5) {
                    HStack(spacing: 2) {
                        ForEach([Color.red, .yellow, .green], id: \.self) { color in
                            Circle().fill(color).frame(width: 4, height: 4)
                        }
                    }
                    RoundedRectangle(cornerRadius: 2).fill(Color.blue).frame(width: 20, height: 6)
                    Spacer()
                }
                .padding(5)
                .background(ink.opacity(0.08))
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(ink.opacity(0.65)).frame(width: 22, height: 4)
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(ink.opacity(0.18)).frame(height: 3)
                    }
                }.padding(7)
            }
            .frame(width: 78, height: 46)
            .background(dark ? Color(white: 0.18) : .white, in: RoundedRectangle(cornerRadius: 5))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .shadow(color: .black.opacity(0.2), radius: 3, y: 2)
        }
    }
}
