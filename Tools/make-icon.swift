import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func drawIcon(size: Int, rounded: Bool, opaque: Bool) -> CGImage {
    let s = CGFloat(size)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let alphaInfo: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: alphaInfo.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    let full = CGRect(x: 0, y: 0, width: s, height: s)
    if !opaque {
        ctx.clear(full)
    }

    let inset: CGFloat = rounded ? s * 0.075 : 0
    let rect = full.insetBy(dx: inset, dy: inset)
    let radius = rounded ? s * 0.215 : 0

    let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    // خلفية متدرجة
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            color(0.24, 0.27, 0.80),
            color(0.32, 0.30, 0.88),
            color(0.46, 0.23, 0.76)
        ] as CFArray,
        locations: [0, 0.55, 1]
    )!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: []
    )

    // إضاءة علوية
    let glow = CGGradient(
        colorsSpace: space,
        colors: [color(1, 1, 1, 0.22), color(1, 1, 1, 0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.maxY - rect.height * 0.16),
        startRadius: 0,
        endCenter: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.maxY - rect.height * 0.16),
        endRadius: rect.width * 0.75,
        options: []
    )

    // مسار التقدّم
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let ringRadius = rect.width * 0.265
    let lineWidth = rect.width * 0.072

    ctx.setLineCap(.round)
    ctx.setLineWidth(lineWidth)

    ctx.setStrokeColor(color(1, 1, 1, 0.20))
    ctx.addEllipse(in: CGRect(
        x: center.x - ringRadius,
        y: center.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    ))
    ctx.strokePath()

    ctx.setStrokeColor(color(1, 1, 1, 1))
    ctx.addArc(
        center: center,
        radius: ringRadius,
        startAngle: .pi / 2,
        endAngle: -.pi * 0.72,
        clockwise: true
    )
    ctx.strokePath()

    // علامة الصح
    let check = CGMutablePath()
    check.move(to: CGPoint(x: center.x - rect.width * 0.115, y: center.y + rect.width * 0.005))
    check.addLine(to: CGPoint(x: center.x - rect.width * 0.020, y: center.y - rect.width * 0.095))
    check.addLine(to: CGPoint(x: center.x + rect.width * 0.135, y: center.y + rect.width * 0.075))
    ctx.addPath(check)
    ctx.setStrokeColor(color(1, 1, 1, 1))
    ctx.setLineWidth(rect.width * 0.078)
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // حد داخلي خفيف
    if rounded {
        ctx.addPath(shape)
        ctx.setStrokeColor(color(1, 1, 1, 0.10))
        ctx.setLineWidth(s * 0.004)
        ctx.strokePath()
    }

    ctx.restoreGState()
    return ctx.makeImage()!
}

func save(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { return }
    try? data.write(to: url)
    print("wrote \(url.lastPathComponent)")
}

let ios = drawIcon(size: 1024, rounded: false, opaque: true)
save(ios, to: URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon-1024.png"))

let mac = drawIcon(size: 1024, rounded: true, opaque: false)
save(mac, to: URL(fileURLWithPath: outDir).appendingPathComponent("MacIcon-1024.png"))

// macOS sizes
let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for item in sizes {
    let image = drawIcon(size: item.px, rounded: true, opaque: false)
    save(image, to: URL(fileURLWithPath: outDir).appendingPathComponent(item.name))
}
