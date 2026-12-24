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
    static func appIcon(for descriptor: ProviderDescriptor, size: CGFloat = 26) -> some View {
        if let app = installedArtwork(for: descriptor) {
            Image(nsImage: app).resizable().frame(width: size, height: size)
        } else if let colorName = descriptor.colorIconName, let color = svg(colorName) {
            let artwork = size * 21 / 26
            Image(nsImage: color).resizable().frame(width: artwork, height: artwork)
                .frame(width: size, height: size)
        } else {
            let glyph = size * 15 / 26
            let tile = size * 21 / 26
            menuIcon(for: descriptor).resizable().foregroundStyle(.white).frame(width: glyph, height: glyph)
                .frame(width: tile, height: tile)
                .background(.black, in: RoundedRectangle(cornerRadius: 5 * size / 26))
                .frame(width: size, height: size)
        }
    }
}
