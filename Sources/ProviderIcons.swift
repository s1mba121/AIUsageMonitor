import AppKit
import SwiftUI

@MainActor
enum ProviderIcons {
    private static var artwork: [String: NSImage] = [:]
    private static var marks: [String: NSImage] = [:]

    private static func installedArtwork(for descriptor: ProviderDescriptor) -> NSImage? {
        if let cached = artwork[descriptor.id] { return cached }
        guard let appName = descriptor.appName else { return nil }
        let paths = [NSHomeDirectory() + "/Applications", "/Applications"]
        for root in paths {
            guard let bundle = Bundle(path: root + "/\(appName).app"),
                  let name = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
                  let url = bundle.url(forResource: (name as NSString).deletingPathExtension, withExtension: "icns"),
                  let image = NSImage(contentsOf: url), image.isValid else { continue }
            artwork[descriptor.id] = image
            return image
        }
        return nil
    }

    private static func svg(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg") else { return nil }
        return NSImage(contentsOf: url)
    }

    static func menuNSImage(for descriptor: ProviderDescriptor) -> NSImage? {
        if let cached = marks[descriptor.id] { return cached }
        let image = svg(descriptor.iconName)
            ?? NSImage(systemSymbolName: descriptor.systemSymbol, accessibilityDescription: descriptor.title)
        image?.size = NSSize(width: 16, height: 16)
        image?.isTemplate = true
        if let image { marks[descriptor.id] = image }
        return image
    }

    static func menuIcon(for descriptor: ProviderDescriptor) -> Image {
        guard let mark = menuNSImage(for: descriptor) else {
            return Image(systemName: descriptor.systemSymbol)
        }
        return Image(nsImage: mark).renderingMode(.template)
    }

    @ViewBuilder
    static func appIcon(for descriptor: ProviderDescriptor) -> some View {
        if let app = installedArtwork(for: descriptor) {
            Image(nsImage: app).resizable().frame(width: 26, height: 26)
        } else if let colorName = descriptor.colorIconName, let color = svg(colorName) {
            Image(nsImage: color).resizable().frame(width: 21, height: 21)
                .frame(width: 26, height: 26)
        } else {
            menuIcon(for: descriptor).resizable().foregroundStyle(.white).frame(width: 15, height: 15)
                .frame(width: 21, height: 21)
                .background(.black, in: RoundedRectangle(cornerRadius: 5))
                .frame(width: 26, height: 26)
        }
    }
}
