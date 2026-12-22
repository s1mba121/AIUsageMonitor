import SwiftUI
import AppKit

@main
struct RenderIcon {
    // ICNS uses a big-endian size including the four-byte type and size fields.
    static func chunk(_ type: String, _ payload: Data) -> Data {
        let size = UInt32(payload.count + 8).bigEndian
        return Data(type.utf8) + withUnsafeBytes(of: size) { Data($0) } + payload
    }

    // macOS reads the small 1x icons as planar ARGB. Encode literal runs of
    // up to 128 bytes per channel, including the alpha plane.
    private static func smallIcon(_ bitmap: NSBitmapImageRep) -> Data {
        var data = Data("ARGB".utf8)
        let pixels = (0..<bitmap.pixelsHigh).flatMap { y in
            (0..<bitmap.pixelsWide).map { x in
                bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
            }
        }
        for channel in [\NSColor.alphaComponent, \.redComponent, \.greenComponent, \.blueComponent] {
            for start in stride(from: 0, to: pixels.count, by: 128) {
                let run = pixels[start...].prefix(128)
                data.append(UInt8(run.count - 1))
                for pixel in run {
                    data.append(UInt8(clamping: Int((pixel[keyPath: channel] * 255).rounded())))
                }
            }
        }
        return data
    }

    @MainActor static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let types = [(16, ["ic04", "ic11"]), (32, ["ic05", "ic12"]),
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
                guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
                let bitmap = NSBitmapImageRep(cgImage: image)
                if type == "ic04" || type == "ic05" {
                    images.append(chunk(type, smallIcon(bitmap)))
                } else if let png = bitmap.representation(using: .png, properties: [:]) {
                    images.append(chunk(type, png))
                } else {
                    throw CocoaError(.fileWriteUnknown)
                }
            }
        }
        try chunk("icns", images).write(to: output, options: .atomic)
    }
}
