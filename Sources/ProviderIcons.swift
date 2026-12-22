import AppKit
import SwiftUI

extension SourceTab {
    // Use the installed app's artwork. SVGs cover CLI-only installs.
    private static let artwork: [SourceTab: NSImage] = {
        var images: [SourceTab: NSImage] = [:]
        let paths = [NSHomeDirectory() + "/Applications", "/Applications"]
        for tab in allCases {
            for root in paths {
                guard let bundle = Bundle(path: root + "/\(tab.title).app"),
                      let name = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
                      let url = bundle.url(forResource: (name as NSString).deletingPathExtension, withExtension: "icns"),
                      let image = NSImage(contentsOf: url), image.isValid else { continue }
                images[tab] = image
                break
            }
        }
        return images
    }()

    private static func svg(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg") else { return nil }
        return NSImage(contentsOf: url)
    }

    private static let codexColor = svg("codex-color")
    private static let marks: [SourceTab: NSImage] = {
        var images: [SourceTab: NSImage] = [:]
        for tab in allCases {
            let image = svg(tab.rawValue) ?? NSImage(systemSymbolName: tab.icon, accessibilityDescription: tab.title)
            image?.size = NSSize(width: 16, height: 16)
            image?.isTemplate = true
            images[tab] = image
        }
        return images
    }()

    var menuIcon: Image {
        guard let mark = Self.marks[self] else { return Image(systemName: icon) }
        return Image(nsImage: mark).renderingMode(.template)
    }

    @ViewBuilder var appIcon: some View {
        if let app = Self.artwork[self] {
            Image(nsImage: app).resizable().frame(width: 26, height: 26)
        } else if self == .codex, let color = Self.codexColor {
            Image(nsImage: color).resizable().frame(width: 21, height: 21)
                .frame(width: 26, height: 26)
        } else {
            menuIcon.resizable().foregroundStyle(.white).frame(width: 15, height: 15)
                .frame(width: 21, height: 21)
                .background(.black, in: RoundedRectangle(cornerRadius: 5))
                .frame(width: 26, height: 26)
        }
    }
}
