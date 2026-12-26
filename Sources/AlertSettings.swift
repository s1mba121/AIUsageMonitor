import SwiftUI

struct AlertSettings: View {
    @ObservedObject var alerts: UsageAlerts
    let registry: ProviderRegistry

    var body: some View {
        Form {
            Section {
                Toggle(localized("alerts.toggle"), isOn: Binding(get: { alerts.enabled }, set: alerts.setEnabled))
                    .disabled(alerts.requesting)
                Toggle(localized("alerts.sound"), isOn: $alerts.options.sound)
                HStack {
                    Button(localized("alerts.test"), action: alerts.sendTest)
                        .disabled(alerts.requesting)
                    Spacer()
                    if let result = alerts.testResult {
                        Text(localized(result))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                LabeledContent(localized("alerts.services")) {
                    HStack(spacing: 14) {
                        ForEach(registry.providers.indices, id: \.self) { index in
                            let provider = registry.providers[index]
                            Toggle(provider.descriptor.title, isOn: Binding(
                                get: { !alerts.options.mutedProviders.contains(provider.id) },
                                set: { enabled in
                                    if enabled { alerts.options.mutedProviders.remove(provider.id) }
                                    else { alerts.options.mutedProviders.insert(provider.id) }
                                }
                            ))
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                LabeledContent(localized("alerts.thresholds")) {
                    HStack(spacing: 14) {
                        ForEach(AlertOptions.levels, id: \.self) { level in
                            Toggle("\(level)%", isOn: Binding(
                                get: { alerts.options.thresholds.contains(level) },
                                set: { enabled in
                                    if enabled { alerts.options.thresholds.insert(level) }
                                    else { alerts.options.thresholds.remove(level) }
                                }
                            ))
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                Toggle(localized("alerts.restored"), isOn: $alerts.options.restored)
            }

            Section(localized("alerts.reminders")) {
                Picker(localized("alerts.forecast"), selection: $alerts.options.forecast) {
                    ForEach(AlertOptions.Forecast.allCases, id: \.self) { lead in
                        Text(localized("alerts.lead.\(lead.rawValue)")).tag(lead)
                    }
                }
                .help(localized("alerts.forecastHint"))
                Toggle(localized("alerts.beforeReset"), isOn: $alerts.options.beforeReset)
                Toggle(isOn: $alerts.options.unusedWeekly) {
                    Text(localized("alerts.weekly"))
                    Text(localized("alerts.weeklyHint"))
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }
}
