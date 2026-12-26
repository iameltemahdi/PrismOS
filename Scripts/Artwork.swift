import AppKit
import Foundation

// Use the same Color Grid artwork in Finder and the default Dock tile.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources")
let catalog = resources.appendingPathComponent("Assets.xcassets")
let folder = catalog.appendingPathComponent("AppIcon.appiconset")

func package(_ source: URL, pixels: Int, padding: Int = 0, to output: URL) throws {
    guard let input = NSBitmapImageRep(data: try Data(contentsOf: source))?.cgImage,
          let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    context.interpolationQuality = .high
    let bounds = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    context.draw(input, in: bounds.insetBy(dx: CGFloat(padding), dy: CGFloat(padding)))
    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: output)
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let label = "AppIcon-\(size)@\(scale)x.png"
        try package(catalog.appendingPathComponent("ColorGridIcon.imageset/ColorGridIcon.png"),
                    pixels: size * scale, to: folder.appendingPathComponent(label))
    }
}
// Preserve the original 142-pixel rocket on a standard macOS optical canvas.
try package(root.appendingPathComponent("Scripts/Artwork/ClassicRocket.png"), pixels: 176, padding: 17,
            to: catalog.appendingPathComponent("ClassicRocketIcon.imageset/ClassicRocketIcon.png"))

if CommandLine.arguments.contains("--icons-only") { exit(0) }

// A field of curved translucent bands with a narrow highlight at each fold.
typealias RGB = SIMD3<Double>
let w = 2880
let h = 1800
let surface = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 3, bitsPerPixel: 24)!
let bytes = surface.bitmapData!
func glow(_ d: Double) -> Double { exp(-d * d) }
func blend(_ a: RGB, _ b: RGB, _ p: Double) -> RGB { a + (b - a) * p }
DispatchQueue.concurrentPerform(iterations: h) { j in
    let y = Double(j) / Double(h)
    for i in 0..<w {
        let x = Double(i) / Double(w)
        var color = blend(RGB(20, 28, 63), RGB(62, 61, 135), x)
        color += RGB(78, 32, 57) * glow((x - 0.94) * 3.7) * glow((y - 0.04) * 3.2)
        color += RGB(0, 52, 85) * glow((x - 0.1) * 3.4) * glow((y - 0.38) * 2.7)
        func fold(_ level: Double, _ width: Double, _ light: RGB, _ base: RGB, _ edge: RGB) {
            let d = (y - level) / width
            let amount = min(1, max(0, d * 25 + 0.5))
            color = blend(color, base + light * glow(d), amount)
            color += edge * glow(d * 17)
        }
        let a = 0.43 + 0.18 * sin(5.85 * x - 1.08) - 0.55 * x
        fold(a, 0.39, blend(RGB(18, 67, 108), RGB(89, 36, 88), x), RGB(21, 25, 66), RGB(8, 9, 19))
        let b = 0.58 + 0.28 * sin(4.55 * x - 0.95) - 0.47 * x
        fold(b, 0.32, blend(RGB(28, 68, 131), RGB(123, 62, 118), x), RGB(17, 22, 61), RGB(14, 14, 24))
        let c = 0.85 - 0.46 * x + 0.12 * sin(5 * x - 0.75)
        fold(c, 0.20, blend(RGB(17, 115, 172), RGB(102, 63, 157), x), RGB(16, 24, 62), RGB(11, 24, 31))
        fold(0.55 + 0.45 * x + 0.21 * sin(4.2 * x), 0.23, RGB(7, 54, 110), RGB(12, 24, 58), RGB(2, 18, 31))
        fold(
            0.84 + 0.14 * sin(4.7 * x - 1.5), 0.2, blend(RGB(10, 29, 91), RGB(57, 32, 119), x), RGB(14, 21, 52),
            RGB(6, 9, 19))
        var seed = UInt32(truncatingIfNeeded: (j * w + i)) &* 2_654_435_761
        seed ^= seed >> 16
        let grain = Double(seed & 255) / 96 - 1.32
        for k in 0...2 { bytes[3 * (j * w + i) + k] = UInt8(clamping: Int(color[k] + grain)) }
    }
}
try surface.representation(using: .jpeg, properties: [.compressionFactor: 0.95])!.write(
    to: resources.appendingPathComponent("Spectrum.jpg"))
