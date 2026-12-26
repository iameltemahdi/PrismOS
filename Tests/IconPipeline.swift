import AppKit

@main struct CacheCheck {
    @MainActor static func main() async throws {
        let cacheURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: cacheURL) }
        let apps = ApplicationDiscovery.scan(roots: ["/System/Applications"]).apps
        guard apps.count > 5 else { fatalError("No system applications found") }
        let plan = apps.map { IconRequest(app: $0, pixels: 184) }
        let clock = ContinuousClock()
        for pass in 1...2 {
            let cache = AppIcons(cacheDirectory: cacheURL)
            let begin = clock.now
            await cache.prefetch(plan)
            let complete = clock.now
            var hits = 0
            for _ in 0..<20 {
                for entry in plan.reversed() {
                    if let image = cache.cachedImage(for: entry.app, pixels: 184), image.width == 184 { hits += 1 }
                }
            }
            print("Pass", pass, "184px icons", apps.count, "prepared", complete - begin, "hits", hits, "in", clock.now - complete)
            precondition(hits == apps.count * 20)
        }
    }
}
