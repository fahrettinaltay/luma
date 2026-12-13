import AppKit
import CoreImage
import SwiftUI

/// Platform-independent RGB color used for dynamic album art ambient glow.
public struct AmbientColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public static let defaultAccent = AmbientColor(red: 0.96, green: 0.25, blue: 0.37)

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    public var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue)
    }

    /// Boosts muddy/dark album averages into a clean, vibrant glass glow tint.
    public func boostedForAmbientGlow() -> AmbientColor {
        let color = NSColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
        guard let hsb = color.usingColorSpace(.sRGB) else { return self }

        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        hsb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

        // Neutral/grayscale cover -> keep subtle cool indigo-silver tint
        if s < 0.08 {
            return AmbientColor(red: 0.42, green: 0.52, blue: 0.72)
        }

        let targetSat = min(max(s * 1.25, 0.48), 0.88)
        let targetBright = min(max(b * 1.2, 0.55), 0.90)
        let boosted = NSColor(hue: h, saturation: targetSat, brightness: targetBright, alpha: 1.0)
            .usingColorSpace(.sRGB) ?? hsb

        return AmbientColor(
            red: Double(boosted.redComponent),
            green: Double(boosted.greenComponent),
            blue: Double(boosted.blueComponent)
        )
    }
}

/// Loads, caches, and extracts dominant ambient colors from album artwork URLs.
@MainActor
public final class ArtworkLoader {
    private let imageCache = NSCache<NSString, NSImage>()
    private let colorCache = NSCache<NSString, NSColor>()
    private let ciContext = CIContext(options: [.workingColorSpace: NSNull()])
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
        imageCache.countLimit = 40
        colorCache.countLimit = 40
    }

    public func loadArtwork(from urlString: String) async -> (image: NSImage, accent: AmbientColor)? {
        let key = urlString as NSString
        if let cachedImage = imageCache.object(forKey: key) {
            let accent = cachedColor(forKey: key) ?? extractAmbientColor(from: cachedImage, cacheKey: key)
            return (cachedImage, accent)
        }

        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            guard let image = NSImage(data: data) else { return nil }
            imageCache.setObject(image, forKey: key)
            let accent = extractAmbientColor(from: image, cacheKey: key)
            return (image, accent)
        } catch {
            return nil
        }
    }

    private func cachedColor(forKey key: NSString) -> AmbientColor? {
        guard let c = colorCache.object(forKey: key)?.usingColorSpace(.sRGB) else { return nil }
        return AmbientColor(
            red: Double(c.redComponent),
            green: Double(c.greenComponent),
            blue: Double(c.blueComponent)
        )
    }

    private func extractAmbientColor(from image: NSImage, cacheKey: NSString) -> AmbientColor {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return .defaultAccent
        }

        let ciImage = CIImage(cgImage: cgImage)
        let extent = ciImage.extent
        guard extent.width > 0, extent.height > 0,
              let filter = CIFilter(
                name: "CIAreaAverage",
                parameters: [
                    kCIInputImageKey: ciImage,
                    kCIInputExtentKey: CIVector(cgRect: extent)
                ]
              ),
              let outputImage = filter.outputImage
        else {
            return .defaultAccent
        }

        var pixel = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            outputImage,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        let raw = AmbientColor(
            red: Double(pixel[0]) / 255.0,
            green: Double(pixel[1]) / 255.0,
            blue: Double(pixel[2]) / 255.0
        )
        let boosted = raw.boostedForAmbientGlow()
        colorCache.setObject(
            NSColor(srgbRed: boosted.red, green: boosted.green, blue: boosted.blue, alpha: 1.0),
            forKey: cacheKey
        )
        return boosted
    }
}
