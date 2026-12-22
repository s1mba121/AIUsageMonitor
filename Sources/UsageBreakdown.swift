import SwiftUI

struct ModelUsage: Identifiable {
    let name: String
    let tokens: Int64
    var id: String { name }
}

struct UsageBreakdown<PeriodPicker: View>: View {
    let source: SourceTab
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

    private let inputColor = Color(red: 0.29, green: 0.54, blue: 0.99)
    private let outputColor = Color(red: 0.08, green: 0.73, blue: 0.60)
    private let cacheColor = Color(red: 0.64, green: 0.47, blue: 0.98)

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Токены").font(.headline)
                Spacer()
                periodPicker()
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
            }
            HStack(alignment: .center) {
                Text(Format.compactTokens(total))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .help(total.formatted())
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Format.requests(requests)).fontWeight(.medium)
                    Text(detail).foregroundStyle(.secondary).help(detailHelp)
                }
                .font(.system(size: 12))
            }
            compositionBar
            HStack(spacing: 8) {
                metric("Вход", input, inputColor)
                metric("Выход", output, outputColor)
                metric("Кэш", cached, cacheColor)
            }
            if total == 0, monthTotal > 0, let showMonth {
                Button("Показать 30 дней · \(Format.compactTokens(monthTotal))", action: showMonth)
                    .buttonStyle(.link)
            }
            Divider()
            modelList
        }
        .monospacedDigit()
        .panelStyle()
    }

    private var compositionBar: some View {
        GeometryReader { proxy in
            let sum = max(1, Double(input) + Double(output) + Double(cached))
            HStack(spacing: 0) {
                inputColor.frame(width: proxy.size.width * Double(input) / sum)
                outputColor.frame(width: proxy.size.width * Double(output) / sum)
                cacheColor.frame(width: proxy.size.width * Double(cached) / sum)
            }
        }
        .frame(height: 7)
        .background(.primary.opacity(0.07))
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func metric(_ title: String, _ amount: Int64, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Text(Format.compactTokens(amount)).font(.system(size: 15, weight: .semibold, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(title) · \(amount.formatted())")
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var modelList: some View {
        HStack {
            Text("По моделям").font(.headline)
            Spacer()
            if models.count > 3 {
                Button(expanded ? "Свернуть" : "Все (\(models.count))") { expanded.toggle() }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
        if models.isEmpty {
            Text("За этот период данных по моделям нет")
                .foregroundStyle(.secondary)
                .font(.system(size: 12))
        } else {
            let maximum = max(models.first?.tokens ?? 0, 1)
            VStack(spacing: 8) {
                ForEach(models.prefix(expanded ? models.count : 3)) { model in
                    HStack(spacing: 10) {
                        Text(model.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                        Capsule().fill(.primary.opacity(0.08))
                            .overlay(alignment: .leading) {
                                Capsule().fill(source.accent)
                                    .frame(width: max(2, 76 * Double(model.tokens) / Double(maximum)))
                            }
                            .frame(width: 76, height: 5)
                        Text(Format.compactTokens(model.tokens))
                            .fontWeight(.medium)
                            .frame(width: 58, alignment: .trailing)
                    }
                    .font(.system(size: 12))
                    .help("\(model.name) · \(model.tokens.formatted())")
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension View {
    func panelStyle() -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.07)))
    }
}
