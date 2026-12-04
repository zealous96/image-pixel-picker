import AppKit
import ImageIO
import PickerCore
import UniformTypeIdentifiers

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String,
                    line: UInt = #line) throws {
    guard condition() else { throw CheckFailure(description: "line \(line): \(message)") }
}

private func require<T>(_ value: T?, line: UInt = #line) throws -> T {
    guard let value else { throw CheckFailure(description: "line \(line): unexpected nil") }
    return value
}

private func checkOriginalPNG() throws {
    let input = try fixture(bytes: [32, 141, 156, 255, 16, 32, 0, 255, 0, 0, 0, 255], width: 2, height: 2)
    let image = try PixelImage(data: input)
    try expect(image.size == CGSize(width: 2, height: 2), "PNG dimensions")
    let sample = try require(image.sample(at: PixelPoint(x: 0, y: 0)))
    try expect(sample.original?.hex == "#208D9C", "original RGB readout")
    try expect(sample.original?.rgb == "32, 141, 156", "RGB formatting")
    try expect(sample.sRGB.hex == "#208D9C", "sRGB readout, got \(sample.sRGB.hex)")
    try expect(image.sample(at: PixelPoint(x: 1, y: 0))?.preferred.hex == "#FF1020", "top-right pixel")
    try expect(image.sample(at: PixelPoint(x: 0, y: 1))?.preferred.hex == "#00FF00", "bottom-left pixel")
    try expect(image.sample(at: PixelPoint(x: 1, y: 1))?.preferred.hex == "#0000FF", "bottom-right pixel")
    try expect(image.sample(at: PixelPoint(x: -1, y: 0)) == nil, "negative bounds")
    try expect(image.sample(at: PixelPoint(x: 2, y: 0)) == nil, "positive bounds")
}

private func checkJPEGOrientation() throws {
    let width = 16, height = 32
    let red = Array(repeating: [255, 0, 0] as [UInt8], count: width * height / 2).flatMap { $0 }
    let blue = Array(repeating: [0, 0, 255] as [UInt8], count: width * height / 2).flatMap { $0 }
    let input = try fixture(bytes: red + blue, width: width, height: height,
                            type: .jpeg, metadata: [kCGImagePropertyOrientation: 6])
    let image = try PixelImage(data: input)
    try expect(image.size == CGSize(width: height, height: width), "rotated JPEG dimensions")
    let left = try require(image.sample(at: PixelPoint(x: 3, y: 3)))
    let right = try require(image.sample(at: PixelPoint(x: 28, y: 3)))
    try expect(left.original == nil, "JPEG should report converted colors")
    try expect(left.sRGB.blue > 230, "rotated left pixel, got \(left.sRGB.hex)")
    try expect(right.sRGB.red > 230, "rotated right pixel, got \(right.sRGB.hex)")
}

private func checkTransparency() throws {
    let input = try fixture(bytes: [200, 120, 16, 64], width: 1, height: 1, alpha: true)
    let image = try PixelImage(data: input)
    let sample = try require(image.sample(at: PixelPoint(x: 0, y: 0)))
    try expect(sample.original == nil, "unverified RGBA should report converted colors")
    try expect(sample.sRGB.alpha == 64, "converted alpha")
    try expect(abs(Int(sample.sRGB.red) - 200) <= 2, "straight red channel, got \(sample.sRGB.red)")
    try expect(abs(Int(sample.sRGB.green) - 120) <= 2, "straight green channel, got \(sample.sRGB.green)")
}

private func checkPlacement() throws {
    let image = CGSize(width: 100, height: 50)
    let viewport = CGSize(width: 400, height: 300)
    let fit = ImagePlacement(image: image, viewport: viewport, margin: 20, zoom: nil)
    try expect(fit.rect == CGRect(x: 20, y: 60, width: 360, height: 180), "centered fit")
    try expect(fit.pixel(at: CGPoint(x: 20, y: 60)) == PixelPoint(x: 0, y: 0), "top-left boundary")
    try expect(fit.pixel(at: CGPoint(x: fit.rect.maxX, y: fit.rect.midY)) == nil, "right boundary")
    try expect(fit.pixel(at: CGPoint(x: 19, y: 60)) == nil, "canvas margin")
    let zoom = ImagePlacement(image: image, viewport: viewport, margin: 20, zoom: 10)
    try expect(zoom.documentSize == CGSize(width: 1040, height: 540), "scrollable size")
    let cell = zoom.rect(for: PixelPoint(x: 99, y: 49))
    try expect(zoom.pixel(at: CGPoint(x: cell.midX, y: cell.midY)) == PixelPoint(x: 99, y: 49),
               "zoomed bottom-right cell")
}

private func checkInvalidFile() throws {
    do {
        _ = try PixelImage(data: Data([1, 2, 3]))
        throw CheckFailure(description: "invalid image decoded successfully")
    } catch PixelImageError.unreadable {
        return
    }
}

private func checkSuppliedImage(_ path: String) throws {
    let image = try PixelImage(url: URL(fileURLWithPath: path))
    let sample = try require(image.sample(at: PixelPoint(x: 100, y: 100)))
    try expect(sample.original?.hex == "#208D9C", "supplied PNG (100, 100)")
    print("  Original \(sample.preferred.hex); sRGB \(sample.sRGB.hex)")
}

private func fixture(bytes: [UInt8], width: Int, height: Int, alpha: Bool = false,
                     type: UTType = .png, metadata: [CFString: Any] = [:]) throws -> Data {
    let provider = try require(CGDataProvider(data: Data(bytes) as CFData))
    let components = alpha ? 4 : 3
    let info = alpha ? CGImageAlphaInfo.last : .none
    let image = try require(CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: components * 8,
        bytesPerRow: width * components, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: info.rawValue), provider: provider, decode: nil,
        shouldInterpolate: false, intent: .defaultIntent
    ))
    let data = NSMutableData()
    let destination = try require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, metadata as CFDictionary)
    try expect(CGImageDestinationFinalize(destination), "encoding test fixture")
    return data as Data
}

@main
enum PixelImageChecks {
    static func main() {
        var checks = [
            ("Exact PNG and bounds", checkOriginalPNG), ("Oriented JPEG", checkJPEGOrientation),
            ("Alpha", checkTransparency), ("Zoom and hit testing", checkPlacement), ("Invalid file", checkInvalidFile)
        ]
        if let path = ProcessInfo.processInfo.environment["PIXEL_PICKER_SAMPLE"] {
            checks.append(("Supplied PNG", { try checkSuppliedImage(path) }))
        }
        var failures = 0
        for (name, check) in checks {
            do {
                try check()
                print("PASS: \(name)")
            } catch {
                print("FAIL: \(name): \(error)")
                failures += 1
            }
        }
        if failures > 0 { exit(1) }
    }
}
