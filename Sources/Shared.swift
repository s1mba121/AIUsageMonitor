import Foundation
import SwiftUI
import AppKit
import ServiceManagement

enum Format {
    static func number<T: BinaryInteger>(_ value: T) -> String {
        IntegerFormatStyle<T>(locale: AppLanguage.current.locale).format(value)
    }

    static func compactTokens(_ value: Int64) -> String {
        let v = Double(value)
        let locale = AppLanguage.current.locale
        if v >= 1_000_000_000 { return String(format: "%.2fB", locale: locale, v / 1_000_000_000) }
        if v >= 1_000_000 { return String(format: "%.1fM", locale: locale, v / 1_000_000) }
        if v >= 1_000 { return String(format: "%.0fK", locale: locale, v / 1_000) }
        return String(value)
    }

    static func requests(_ count: Int) -> String {
        let value = number(count)
        if AppLanguage.current == .english {
            return count == 1 ? localized("requests.one", value) : localized("requests.many", value)
        }
        switch (count % 100, count % 10) {
        case (11...14, _): return localized("requests.many", value)
        case (_, 1): return localized("requests.one", value)
        case (_, 2...4): return localized("requests.few", value)
        default: return localized("requests.many", value)
        }
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", locale: AppLanguage.current.locale, value)
    }

    static func displayPercent(_ value: Double) -> String {
        let bounded = min(100, max(0, value))
        return bounded.rounded() == bounded ? percentShort(bounded) : percent(bounded)
    }

    static func percentShort(_ value: Double) -> String {
        String(format: "%.0f%%", value)
    }

    static func dollars(cents: Double) -> String {
        String(format: "$%.2f", locale: AppLanguage.current.locale, cents / 100)
    }

    static func resetLabel(_ date: Date, now: Date) -> String {
        let seconds = max(0, date.timeIntervalSince(now))
        if seconds < 60 { return localized("reset.soon") }
        let totalMinutes = Int(seconds / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 { return localized("reset.days", String(days), String(hours)) }
        if hours > 0 { return localized("reset.hours", String(hours), String(minutes)) }
        return localized("reset.minutes", String(minutes))
    }

    static func resetDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(AppLanguage.current.locale))
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().second().locale(AppLanguage.current.locale))
    }

    static func dayLabel(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(AppLanguage.current.locale))
    }

    static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func dayKey(_ date: Date) -> String {
        dayKeyFormatter.string(from: date)
    }

    static func dayDate(_ key: String) -> Date? {
        dayKeyFormatter.date(from: key)
    }
}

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
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let retry {
                Button(localized("retry"), action: retry)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .fixedSize()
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
                .font(.system(size: 15, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(localized("retry"), action: retry)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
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
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 46)
    }
}
