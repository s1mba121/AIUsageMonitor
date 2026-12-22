import Foundation
import SwiftUI
import AppKit
import ServiceManagement

// MARK: - Formatting

enum Format {
    static func compactTokens(_ value: Int64) -> String {
        let v = Double(value)
        if v >= 1_000_000_000 { return String(format: "%.2fB", v / 1_000_000_000) }
        if v >= 1_000_000 { return String(format: "%.1fM", v / 1_000_000) }
        if v >= 1_000 { return String(format: "%.0fK", v / 1_000) }
        return "\(value)"
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }

    static func percentShort(_ value: Double) -> String {
        String(format: "%.0f%%", value)
    }

    static func dollars(cents: Double) -> String {
        String(format: "$%.2f", cents / 100)
    }

    static func countdown(to date: Date, now: Date = Date()) -> String {
        let seconds = max(0, date.timeIntervalSince(now))
        let totalMinutes = Int(seconds / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 { return "\(days) д \(hours) ч" }
        if hours > 0 { return "\(hours) ч \(minutes) мин" }
        return "\(minutes) мин"
    }

    static let resetFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMM, HH:mm"
        return f
    }()

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let dayLabelFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMM"
        return f
    }()

    static func dayKey(_ date: Date) -> String {
        dayKeyFormatter.string(from: date)
    }

    static func dayDate(_ key: String) -> Date? {
        dayKeyFormatter.date(from: key)
    }
}

// MARK: - Shared status styling

enum UsageStatus {
    static func text(_ percent: Double) -> String {
        if percent >= 90 { return "Почти исчерпано" }
        if percent >= 70 { return "Больше половины" }
        return "Есть запас"
    }

    static func color(_ percent: Double) -> Color {
        if percent >= 90 { return Color(red: 0.93, green: 0.27, blue: 0.31) }
        if percent >= 70 { return Color(red: 0.96, green: 0.58, blue: 0.18) }
        return Color(red: 0.22, green: 0.76, blue: 0.55)
    }
}

// MARK: - Launch at login

enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ enabled: Bool) throws {
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        }
    }
}

// MARK: - Shared UI components

struct PopoverBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color.accentColor.opacity(0.07), Color.clear],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.primary.opacity(0.045))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }
}

struct ProgressRing: View {
    let percent: Double?
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.13), lineWidth: 8)
            if let percent {
                Circle()
                    .trim(from: 0, to: min(max(percent / 100, 0), 1))
                    .stroke(
                        AngularGradient(
                            colors: [color.opacity(0.55), color],
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.45), value: percent)
            }
            VStack(spacing: 0) {
                Text(percent.map { Format.percent($0) } ?? "—")
                    .font(.system(size: percent == nil ? 17 : 19, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("из лимита")
                    .font(.system(size: 7.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

struct TokenTile: View {
    let label: String
    let value: Int64
    let color: Color
    var help: String? = nil

    var body: some View {
        if let help {
            content.help(help)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
            Text(Format.compactTokens(value))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ModelBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.55), Color.accentColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(2, geometry.size.width * min(max(fraction, 0), 1)))
            }
        }
    }
}

struct ErrorBanner: View {
    let text: String
    let retry: (() -> Void)?

    init(text: String, retry: (() -> Void)? = nil) {
        self.text = text
        self.retry = retry
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let retry {
                Button("Повторить", action: retry)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct EmptyErrorState: View {
    let icon: String
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.orange)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Повторить", action: retry)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 34)
    }
}

struct LoadingState: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 46)
    }
}

struct PopoverFooter: View {
    let isHealthy: Bool
    let updatedAt: Date
    let detail: String?
    let linkTitle: String
    let linkURL: URL

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Circle()
                    .fill(isHealthy ? Color.green.opacity(0.8) : Color.orange)
                    .frame(width: 5, height: 5)
                Text("Обновлено \(Format.timeFormatter.string(from: updatedAt))")
                if let detail {
                    Text("· \(detail)")
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            Button(linkTitle) {
                NSWorkspace.shared.open(linkURL)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .font(.system(size: 10))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.03))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 1)
        }
    }
}
