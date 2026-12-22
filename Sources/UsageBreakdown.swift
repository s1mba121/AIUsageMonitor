import SwiftUI

struct ModelUsage: Identifiable {
    let name: String
    let tokens: Int64
    var id: String { name }
    var title: String { name == "unknown" ? localized("models.unknown") : name }
}

struct UsageBreakdown<PeriodPicker: View>: View {
    let total: Int64
    let input: Int64
    let output: Int64
    let cached: Int64
    let requests: Int
    let detail: String
    let detailHelp: String
    let models: [ModelUsage]
    var monthTotal: Int64 = 0
    var showMonth: (() -> Void)?
    @ViewBuilder var periodPicker: () -> PeriodPicker
    @State private var expanded = false

    var body: some View {
        Divider()
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(localized("tokens")).fontWeight(.semibold)
                Spacer()
                periodPicker()
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
            }
            HStack(alignment: .firstTextBaseline) {
                Text(Format.compactTokens(total))
                    .font(.title2.weight(.medium))
                    .help(Format.number(total))
                Spacer()
                Text(Format.requests(requests))
            }
            HStack {
                metric(localized("tokens.input"), input)
                Spacer()
                metric(localized("tokens.output"), output)
                Spacer()
                metric(localized("tokens.cache"), cached)
            }
            .font(.callout)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .help(detailHelp)
            if total == 0, monthTotal > 0, let showMonth {
                Button(localized("period.showMonth", Format.compactTokens(monthTotal)), action: showMonth)
                    .buttonStyle(.link)
            }
        }
        .monospacedDigit()
        if !models.isEmpty {
            Divider()
            VStack(spacing: 7) {
                HStack {
                    Text(localized("models")).fontWeight(.semibold)
                    Spacer()
                    if models.count > 3 {
                        Button(expanded ? localized("models.collapse") : localized("models.show", Format.number(models.count))) { expanded.toggle() }
                            .buttonStyle(.link)
                            .font(.callout)
                    }
                }
                ForEach(models.prefix(expanded ? models.count : 3)) { model in
                    HStack(spacing: 10) {
                        Text(model.title).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text(Format.compactTokens(model.tokens))
                            .monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                        Text(share(of: model.tokens))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                    .font(.callout)
                    .help("\(model.title) · \(Format.number(model.tokens))")
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func share(of amount: Int64) -> String {
        guard total > 0 else { return "—" }
        let percent = 100 * Double(amount) / Double(total)
        return percent > 0 && percent < 1 ? "<1%" : Format.percentShort(percent)
    }

    private func metric(_ title: String, _ amount: Int64) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Text(Format.compactTokens(amount)).monospacedDigit()
        }
        .help("\(title) · \(Format.number(amount))")
        .accessibilityElement(children: .combine)
    }
}
