import SwiftUI

protocol ActivityPoint {
    var id: String { get }
    var date: Date { get }
    var tokens: Int64 { get }
}

protocol ActivitySummary {
    var lifetimeTokens: Int64? { get }
    var peakDailyTokens: Int64? { get }
    var currentStreakDays: Int? { get }
    var longestStreakDays: Int? { get }
}

extension CodexDailyPoint: ActivityPoint {}
extension ClaudeDailyPoint: ActivityPoint {}
extension CodexAccountSummary: ActivitySummary {}
extension ClaudeAccountSummary: ActivitySummary {}

struct ActivityPanel<Point: ActivityPoint>: View {
    let points: [Point]
    let summary: any ActivitySummary
    let source: String
    @State private var hoveredID: String?

    var body: some View {
        let peak = max(points.map(\.tokens).max() ?? 0, 1)
        let hovered = points.first { $0.id == hoveredID }
        VStack(spacing: 9) {
            HStack {
                Text(localized("activity")).font(.headline)
                Spacer()
                Group {
                    if let hovered {
                        Text("\(Format.dayLabel(hovered.date)) · \(Format.compactTokens(hovered.tokens))")
                    } else {
                        Text(source)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(points, id: \.id) { point in
                    let active = point.id == (hoveredID ?? points.last?.id)
                    let height = 40 * Double(point.tokens) / Double(peak)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(active ? Color.accentColor : Color.secondary.opacity(0.46))
                        .frame(height: point.tokens == 0 ? 2 : max(4, height))
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .bottom)
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside { hoveredID = point.id }
                            else if hoveredID == point.id { hoveredID = nil }
                        }
                        .help("\(Format.dayLabel(point.date)) · \(Format.number(point.tokens))")
                        .accessibilityLabel("\(Format.dayLabel(point.date)) · \(Format.number(point.tokens))")
                }
            }
            HStack {
                stat(localized("activity.lifetime"), summary.lifetimeTokens.map(Format.compactTokens) ?? "—")
                stat(localized("activity.peak"), summary.peakDailyTokens.map(Format.compactTokens) ?? "—")
                stat(localized("activity.streak"), summary.currentStreakDays.map(String.init) ?? "—")
                    .help(summary.longestStreakDays == 1
                          ? localized("activity.recordOne")
                          : localized("activity.record", Format.number(summary.longestStreakDays ?? 0)))
            }
        }
        .monospacedDigit()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}