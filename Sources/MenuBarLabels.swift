import SwiftUI

struct ProviderMenuBarLabel<Provider: UsageProvider>: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject var provider: Provider

    var body: some View {
        let model = provider.menuBar(remaining: settings.showRemaining)
        HStack(spacing: 5) {
            ProviderIcons.menuIcon(for: provider.descriptor)
            Text(model.text)
                .monospacedDigit()
        }
        .help(model.help)
    }
}
