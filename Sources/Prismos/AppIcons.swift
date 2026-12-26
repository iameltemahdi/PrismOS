import AppKit

struct IconViewport: Equatable {
    let pixels: Int
    let miniature: Int
    let page: Int
    let capacity: Int

    init(size: CGFloat, scale: CGFloat, page: Int, capacity: Int) {
        pixels = AppIcons.pixels(size: size, scale: scale)
        miniature = AppIcons.pixels(size: IconRequest.thumbnailSize(for: size), scale: scale)
        self.page = page
        self.capacity = capacity
    }
}

@MainActor
final class AppIcons {
    private let cache = NSCache<NSString, CGImage>()
    private let workers = OperationQueue()
    private let disk: IconRasterStore
    private struct Request {
        let operation: BlockOperation
        let task: Task<CGImage?, Never>
    }
    private var pending = [String: Request]()
    private var revision = 0
    private var writtenBytes = 0

    init(cacheDirectory: URL? = nil) {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        disk = IconRasterStore(directory: cacheDirectory ?? caches.appendingPathComponent(
            "\(Bundle.main.bundleIdentifier ?? "Prismos")/Icons-v1", isDirectory: true))
        cache.countLimit = 768
        cache.totalCostLimit = 64 * 1024 * 1024
        workers.name = "Prismos.IconRasterization"
        workers.maxConcurrentOperationCount = 3
        workers.qualityOfService = .userInitiated
        workers.addOperation { [disk] in disk.trim() }
    }

    nonisolated static func pixels(size: CGFloat, scale: CGFloat) -> Int {
        max(1, min(512, Int((size * scale).rounded(.up))))
    }

    private func cacheKey(for app: InstalledApp, pixels: Int) -> String {
        "\(revision)|\(pixels)|\(app.modified?.timeIntervalSince1970.bitPattern ?? 0)|\(app.version ?? "")|\(app.path)"
    }

    func cachedImage(for app: InstalledApp, pixels: Int) -> CGImage? {
        cache.object(forKey: cacheKey(for: app, pixels: pixels) as NSString)
    }

    func image(for app: InstalledApp, pixels: Int = 184, priority: Operation.QueuePriority = .normal) async -> CGImage? {
        let revision = self.revision
        let key = cacheKey(for: app, pixels: pixels)
        if let image = cache.object(forKey: key as NSString) { return image }
        if let request = pending[key] {
            if request.operation.queuePriority.rawValue < priority.rawValue {
                request.operation.queuePriority = priority
            }
            return await request.task.value
        }
        let operation = BlockOperation()
        operation.queuePriority = priority
        let task = Task<CGImage?, Never> {
            defer { pending[key] = nil }
            guard revision == self.revision else { return nil }
            let (image, written): (CGImage?, Int) = await withCheckedContinuation { continuation in
                operation.addExecutionBlock { [disk] in
                    autoreleasepool {
                        let url = disk.location(for: app, pixels: pixels)
                        if let url, let hit = disk.read(url, pixels: pixels) {
                            continuation.resume(returning: (hit, 0))
                            return
                        }
                        let rendered = Self.renderIcon(for: app.path, pixels: pixels)
                        if let url, let rendered { disk.write(rendered, to: url) }
                        continuation.resume(returning: (rendered, pixels * pixels * 4))
                    }
                }
                workers.addOperation(operation)
            }
            guard revision == self.revision, let image else { return nil }
            cache.setObject(image, forKey: key as NSString, cost: image.bytesPerRow * image.height)
            writtenBytes += written
            if writtenBytes >= 8 * 1024 * 1024 {
                writtenBytes = 0
                workers.addOperation { [disk] in disk.trim() }
            }
            return image
        }
        pending[key] = Request(operation: operation, task: task)
        return await task.value
    }

    // Keep speculative work shallow so opening a folder or searching can jump ahead.
    func prefetch(_ requests: [IconRequest]) async {
        await withTaskGroup(of: Void.self) { group in
            var inFlight = 0
            for request in requests {
                if Task.isCancelled { break }
                guard cachedImage(for: request.app, pixels: request.pixels) == nil else { continue }
                if inFlight == 3 { await group.next() } else { inFlight += 1 }
                if Task.isCancelled { break }
                group.addTask { [weak self] in
                    _ = await self?.image(for: request.app, pixels: request.pixels, priority: .low)
                }
            }
        }
    }

    func clear() {
        revision += 1
        cache.removeAllObjects()
        workers.addBarrierBlock { [disk] in disk.trim(to: 0) }
    }

    private nonisolated static func renderIcon(for path: String, pixels: Int) -> CGImage? {
        let original = NSWorkspace.shared.icon(forFile: path)
        var requested = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        guard let source = original.cgImage(forProposedRect: &requested, context: nil, hints: nil),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                      bytesPerRow: pixels * 4, space: IconRasterStore.space,
                                      bitmapInfo: IconRasterStore.format.rawValue) else { return nil }
        let extent = CGFloat(pixels)
        let factor = extent / CGFloat(max(source.width, source.height))
        let width = CGFloat(source.width) * factor
        let height = CGFloat(source.height) * factor
        let fitted = CGRect(x: (extent - width) / 2, y: (extent - height) / 2, width: width, height: height)
        context.interpolationQuality = .high
        context.draw(source, in: fitted)
        return context.makeImage()
    }
}
