import SwiftUI

struct PrivacySettings: View {
    @ObservedObject var settings: AppSettings
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        Form {
            Section {
                Toggle(localized("privacy.hideEmail"), isOn: $settings.hideEmail)
                Toggle(isOn: $settings.widgets.sharing) {
                    Text(localized("privacy.sharing"))
                    Text(localized("privacy.sharingDetail"))
                }
            }
            Section(localized("privacy.storage")) {
                Label {
                    Text(localized("privacy.sessions")).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "internaldrive") }
                Label {
                    Text(localized("privacy.network")).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "network") }
            }
            Section(localized("privacy.history")) {
                Text(localized("privacy.historyDetail")).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(localized("privacy.clear"), role: .destructive) { confirmClear = true }
                    if cleared {
                        Spacer()
                        Label(localized("privacy.cleared"), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary).font(.callout)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .alert(localized("privacy.confirm"), isPresented: $confirmClear) {
            Button(localized("alerts.cancel"), role: .cancel) {}
            Button(localized("privacy.clear"), role: .destructive) {
                UsageAlerts.shared.clearHistory()
                cleared = true
            }
        } message: { Text(localized("privacy.confirmDetail")) }
    }
}
