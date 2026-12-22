import SwiftUI
import AppKit

@main
struct RenderIcon {
    // ICNS uses a big-endian size including the four-byte type and size fields.
    static func chunk(_ type: String, _ payload: Data) -> Data {
        let size = UInt32(payload.count + 8).bigEndian
        return Data(type.utf8) + withUnsafeBytes(of: size) { Data($0) } + payload
    }

    @MainActor static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let types = [(16, ["icp4", "ic11"]), (32, ["icp5", "ic12"]),
                     (128, ["ic07", "ic13"]), (256, ["ic08", "ic14"]), (512, ["ic09", "ic10"])]
        var images = Data()
        for (points, variants) in types {
            for (index, type) in variants.enumerated() {
                let scale = index + 1
                let size = CGFloat(points * scale)
                let inset = (size * 0.098).rounded()
                let icon = AppIcon()
                    .padding(inset)
                    .shadow(color: .black.opacity(0.26), radius: size * 0.024, y: size * 0.021)
                    .frame(width: size, height: size)
                let renderer = ImageRenderer(content: icon)
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { throw CocoaError(.fileWriteUnknown) }
                images.append(chunk(type, png))
            }
        }
        try chunk("icns", images).write(to: output, options: .atomic)
    }
}
