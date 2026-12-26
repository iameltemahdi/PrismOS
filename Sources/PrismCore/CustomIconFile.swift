import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Store one normalized image separately so moving an app never rewrites image data.
struct CustomIconFile: Sendable {
    let url: URL

    enum Failure: LocalizedError {
        case invalid, tooLarge, conversion

        var errorDescription: String? {
            switch self {
            case .invalid: String(localized: "Choose a readable PNG, JPEG, HEIC, TIFF, WebP or ICNS image.")
            case .tooLarge: String(localized: "Choose an image under 32 MB and no larger than 16,384 pixels per side.")
            case .conversion: String(localized: "The image could not be converted to an app icon.")
            }
        }
    }

    static let types: [UTType] = [.png, .jpeg, .heic, .tiff, .webP, .icns]

    private func decode(_ file: URL) throws -> CGImage {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize else { throw Failure.invalid }
        guard size < 32 * 1024 * 1024 else { throw Failure.tooLarge }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source) as String?,
              Self.types.contains(where: { $0.identifier == type }) else { throw Failure.invalid }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { throw Failure.invalid }
        var best = 0
        var longest = 0
        // ICNS files package several representations. Other formats use the first frame.
        for index in 0..<(type == UTType.icns.identifier ? min(count, 64) : 1) {
            guard let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  let width = info[kCGImagePropertyPixelWidth] as? Int,
                  let height = info[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0 else { continue }
            guard max(width, height) <= 16_384 else { throw Failure.tooLarge }
            if max(width, height) > longest { best = index; longest = max(width, height) }
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024
        ]
        guard longest > 0, let image = CGImageSourceCreateThumbnailAtIndex(source, best, options as CFDictionary)
        else { throw Failure.invalid }
        return image
    }

    func read() throws -> CGImage? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try decode(url)
    }

    func install(from source: URL) throws -> CGImage {
        let image = try decode(source)
        let side = 1024
        guard let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure.conversion }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let inner = source.pathExtension.lowercased() == "icns" ? bounds : bounds.insetBy(dx: 99, dy: 99)
        let factor = inner.width / CGFloat(max(image.width, image.height))
        let size = CGSize(width: CGFloat(image.width) * factor, height: CGFloat(image.height) * factor)
        let target = CGRect(x: inner.midX - size.width / 2, y: inner.midY - size.height / 2,
                            width: size.width, height: size.height)
        canvas.interpolationQuality = .high
        canvas.draw(image, in: target)
        let png = NSMutableData()
        guard let result = canvas.makeImage(),
              let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure.conversion }
        CGImageDestinationAddImage(destination, result, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.conversion }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (png as Data).write(to: url, options: .atomic)
        return result
    }

    func remove() throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
