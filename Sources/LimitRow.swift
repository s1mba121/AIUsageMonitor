import SwiftUI

struct AccountLine: View {
    @ObservedObject private var settings = AppSettings.shared
    let plan: String
    let email: String

    var body: some View {
        HStack(spacing: 8) {
            Text(plan).fontWeight(.medium).layoutPriority(1)
            Spacer(minLength: 0)
            if !settings.hideEmail {
                Text(email).foregroundStyle(.secondary).truncationMode(.middle).help(email)
            }
        }
        .font(.callout)
        .lineLimit(1)
    }
}

struct LimitRow: View {
    let title: String
    let used: Double?
    let reset: Date?
    let now: Date
    var blocked = false
    var hint: String?

    private var expired: Bool { reset.map { $0 <= now } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).fontWeight(.semibold)
                Spacer(minLength: 4)
                if let used, !expired {
                    let exhausted = blocked || used >= 100
                    Text(exhausted ? localized("limit.exhausted") : localized("limit.used", Format.displayPercent(used)))
                        .foregroundStyle(exhausted ? Color.red : Color.primary)
                } else {
                    Text(expired ? localized("limit.expired") : localized("unavailable"))
                        .foregroundStyle(.secondary)
                }
            }
            if let used, !expired {
                let tint: Color = blocked || used >= 90 ? .red : used >= 70 ? .orange : .accentColor
                GeometryReader { proxy in
                    Capsule().fill(.primary.opacity(0.10))
                        .overlay(alignment: .leading) {
                            Capsule().fill(tint)
                                .frame(width: proxy.size.width * min(max(used / 100, 0), 1))
                        }
                }
                .frame(height: 5)
                .padding(.vertical, 3)
                .help(localized("limit.left", Format.displayPercent(blocked ? 0 : 100 - used)))
                HStack {
                    if let reset {
                        Text(Format.resetLabel(reset, now: now))
                        Spacer(minLength: 2)
                        Text(Format.resetDate(reset))
                    } else {
                        Text(localized("limit.unknownReset"))
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            } else if let hint, !expired {
                Text(hint).foregroundStyle(.secondary).font(.callout)
            }
        }
        .monospacedDigit()
    }
}
