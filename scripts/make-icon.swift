import AppKit
import ImageIO
import UniformTypeIdentifiers

func rgb(_ value: Int) -> CGColor {
    CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1)
}

func icon(side: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(side) / 1024
    context.scaleBy(x: scale, y: scale)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    context.addPath(CGPath(roundedRect: tile, cornerWidth: 187, cornerHeight: 187, transform: nil))
    context.setFillColor(rgb(0x1D2828))
    context.fillPath()

    context.setLineWidth(42)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setStrokeColor(rgb(0xE6F1EC))
    for x: CGFloat in [289, 735] {
        for y: CGFloat in [289, 735] {
            let dx: CGFloat = x < 512 ? 94 : -94
            let dy: CGFloat = y < 512 ? 94 : -94
            context.move(to: CGPoint(x: x + dx, y: y))
            context.addLine(to: CGPoint(x: x, y: y))
            context.addLine(to: CGPoint(x: x, y: y + dy))
        }
    }
    context.strokePath()
    context.setFillColor(rgb(0x70D7BC))
    context.fill(CGRect(x: 391, y: 391, width: 242, height: 242))
    context.setFillColor(rgb(0xB6F0E0))
    context.fill(CGRect(x: 391, y: 527, width: 106, height: 106))
    return context.makeImage()!
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for base in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let suffix = density == 2 ? "@2x" : ""
        let file = directory.appendingPathComponent("icon_\(base)x\(base)\(suffix).png")
        let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, icon(side: base * density), nil)
        precondition(CGImageDestinationFinalize(destination))
    }
}
