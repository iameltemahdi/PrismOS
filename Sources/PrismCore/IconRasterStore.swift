import CoreGraphics
import CryptoKit
import Foundation

/// Private, disposable cache. All file operations run on icon workers.
/// The cache contains only square, tightly packed premultiplied RGBA8 pixels.
struct IconRasterStore: Sendable {
    let directory: URL
    let byteLimit: Int
    static let format = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    init(directory: URL, byteLimit: Int = 96 * 1024 * 1024) {
        self.directory = directory
        self.byteLimit = byteLimit
    }

    func location(for app: InstalledApp, pixels: Int) -> URL? {
        guard let modified = app.modified, (1...512).contains(pixels) else { return nil }
        let key = "\(pixels)|\(modified.timeIntervalSince1970.bitPattern)|\(app.version ?? "")|\(app.path)"
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name).appendingPathExtension("rgba")
    }

    func read(_ url: URL, pixels: Int) -> CGImage? {
        guard (1...512).contains(pixels),
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let count = pixels * pixels * 4
        guard let bytes = try? handle.read(upToCount: count + 1), bytes.count == count,
              let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: pixels, height: pixels, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: pixels * 4, space: Self.space, bitmapInfo: Self.format,
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    func write(_ image: CGImage, to url: URL) {
        guard image.width == image.height, image.bytesPerRow == image.width * 4,
              image.bitsPerPixel == 32, let data = image.dataProvider?.data else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? (data as Data).write(to: url, options: .atomic)
    }

    func trim(to limit: Int? = nil) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
        let entries = urls.compactMap { url -> (URL, Date, Int)? in
            guard url.pathExtension == "rgba", let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true else { return nil }
            return (url, values.contentModificationDate ?? .distantPast, values.fileSize ?? 0)
        }
        var total = entries.reduce(0) { $0 + $1.2 }
        let budget = limit ?? byteLimit
        guard total > budget else { return }
        for (url, _, bytes) in entries.sorted(by: { $0.1 < $1.1 }) {
            if total <= budget { break }
            try? FileManager.default.removeItem(at: url)
            total -= bytes
        }
    }
}
