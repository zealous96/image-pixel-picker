import AppKit
import ImageIO
import UniformTypeIdentifiers

public struct Pixel: Equatable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8
    public let alpha: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    public var rgb: String { "\(red), \(green), \(blue)" }
}

public struct PixelPoint: Equatable {
    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public struct PixelSample {
    public let point: PixelPoint
    public let original: Pixel?
    public let sRGB: Pixel

    public var preferred: Pixel { original ?? sRGB }
}

public enum PixelImageError: Error, Equatable {
    case unreadable
    case tooLarge
}

public final class PixelImage {
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private let original: NSBitmapImageRep?
    public let image: CGImage
    public let frameCount: Int
    public let format: String

    public var width: Int { image.width }
    public var height: Int { image.height }
    public var size: CGSize { CGSize(width: width, height: height) }

    public convenience init(url: URL) throws {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            throw PixelImageError.unreadable
        }
        try self.init(data: data)
    }

    public init(data: Data) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw PixelImageError.unreadable }
        guard width <= 48_000_000 / height else { throw PixelImageError.tooLarge }

        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        var options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        let decoded: CGImage?
        if (2...8).contains(orientation) {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            options[kCGImageSourceCreateThumbnailWithTransform] = true
            options[kCGImageSourceThumbnailMaxPixelSize] = max(width, height)
            decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        } else {
            decoded = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
        }
        let swapped = (5...8).contains(orientation)
        guard let decoded, decoded.width == (swapped ? height : width),
              decoded.height == (swapped ? width : height) else { throw PixelImageError.unreadable }

        image = decoded
        frameCount = CGImageSourceGetCount(source)
        let type = CGImageSourceGetType(source).flatMap { UTType($0 as String) }
        format = type?.preferredFilenameExtension?.uppercased() ?? "IMAGE"
        original = type == .png && orientation == 1
            ? Self.originalBitmap(data: data, width: width, height: height) : nil
    }

    public func sample(at point: PixelPoint) -> PixelSample? {
        guard (0..<width).contains(point.x), (0..<height).contains(point.y),
              let crop = image.cropping(to: CGRect(x: point.x, y: point.y, width: 1, height: 1)),
              let converted = Self.sRGBPixel(crop) else { return nil }
        var raw: Pixel?
        if let original {
            var values = [Int](repeating: 0, count: 3)
            original.getPixel(&values, atX: point.x, y: point.y)
            raw = Pixel(red: UInt8(values[0]), green: UInt8(values[1]), blue: UInt8(values[2]))
        }
        return PixelSample(point: point, original: raw, sRGB: converted)
    }

    private static func originalBitmap(data: Data, width: Int, height: Int) -> NSBitmapImageRep? {
        // ImageIO exposes decoded storage, not the PNG's color type. IHDR identifies direct RGB.
        let header = Array(data.prefix(26))
        guard header.count == 26, header[12...15].elementsEqual("IHDR".utf8),
              header[24] == 8, header[25] == 2,
              let bitmap = NSBitmapImageRep(data: data),
              bitmap.pixelsWide == width, bitmap.pixelsHigh == height,
              bitmap.bitsPerSample == 8, bitmap.samplesPerPixel == 3, !bitmap.hasAlpha else { return nil }
        return bitmap
    }

    private static func sRGBPixel(_ image: CGImage) -> Pixel? {
        // Keep premultiplication in floating point until quantizing the unassociated sample.
        var components = [Float](repeating: 0, count: 4)
        return components.withUnsafeMutableBytes { buffer in
            let format = CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 32,
                bytesPerRow: 16, space: sRGB, bitmapInfo: format
            ) else { return nil }
            context.setBlendMode(.copy)
            context.setRenderingIntent(.relativeColorimetric)
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let rgba = buffer.bindMemory(to: Float.self)
            let alpha = rgba[3]
            guard alpha.isFinite, alpha > 0 else {
                return Pixel(red: 0, green: 0, blue: 0, alpha: 0)
            }
            func quantize(_ value: Float) -> UInt8 {
                value.isFinite ? UInt8((min(max(value, 0), 1) * 255).rounded()) : 0
            }
            return Pixel(red: quantize(rgba[0] / alpha), green: quantize(rgba[1] / alpha),
                         blue: quantize(rgba[2] / alpha), alpha: quantize(alpha))
        }
    }
}

public struct ImagePlacement: Equatable {
    public let rect: CGRect
    public let documentSize: CGSize
    public let scale: CGFloat
    private let imageSize: CGSize

    public init(image: CGSize, viewport: CGSize, margin: CGFloat, zoom: CGFloat?) {
        imageSize = image
        let fit = min(max(1, viewport.width - 2 * margin) / image.width,
                      max(1, viewport.height - 2 * margin) / image.height)
        scale = zoom ?? min(fit, 8)
        let drawn = CGSize(width: image.width * scale, height: image.height * scale)
        documentSize = CGSize(width: max(viewport.width, drawn.width + 2 * margin),
                              height: max(viewport.height, drawn.height + 2 * margin))
        rect = CGRect(x: ((documentSize.width - drawn.width) / 2).rounded(.down),
                      y: ((documentSize.height - drawn.height) / 2).rounded(.down),
                      width: drawn.width, height: drawn.height)
    }

    public func pixel(at location: CGPoint) -> PixelPoint? {
        guard rect.contains(location) else { return nil }
        return PixelPoint(x: min(Int(imageSize.width) - 1, Int((location.x - rect.minX) / scale)),
                          y: min(Int(imageSize.height) - 1, Int((location.y - rect.minY) / scale)))
    }

    public func rect(for pixel: PixelPoint) -> CGRect {
        CGRect(x: rect.minX + CGFloat(pixel.x) * scale, y: rect.minY + CGFloat(pixel.y) * scale,
               width: scale, height: scale)
    }
}
