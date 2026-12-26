import Foundation

struct IconRequest: Equatable, Sendable {
    let app: InstalledApp
    let pixels: Int

    static func thumbnailSize(for size: Double) -> Double { size * 0.82 * 0.27 }

    /// Visit the current page first, then alternate outward. Prepare folder previews
    /// at their actual size before spending memory on opening those folders.
    static func plan(slots: [Slot], folders: [AppFolder], installed: [String: InstalledApp],
                     details: [String: AppDetails], page: Int, capacity: Int, pixels: Int,
                     miniature: Int, budget: Int = 44 * 1024 * 1024) -> [Self] {
        guard !slots.isEmpty, capacity > 0, pixels > 0, miniature > 0 else { return [] }
        let last = (slots.count - 1) / capacity
        let center = max(0, min(page, last))
        let byID = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0.members) })
        var requests = [Self]()
        var contents = [InstalledApp]()
        var remaining = budget
        func append(_ app: InstalledApp, _ size: Int) -> Bool {
            let cost = size * size * 4
            guard requests.count < 600, remaining >= cost else { return false }
            requests.append(Self(app: app, pixels: size))
            remaining -= cost
            return true
        }
        for distance in 0...max(center, last - center) {
            let pages = distance == 0 ? [center] : [center + distance, center - distance]
            for index in pages where (0...last).contains(index) {
                let start = index * capacity
                for slot in slots[start..<min(slots.count, start + capacity)] {
                    switch slot {
                    case .app(let id):
                        if let app = installed[id], details[id]?.hidden != true,
                           !append(app, pixels) { return requests }
                    case .folder(let id):
                        var preview = 0
                        for member in byID[id] ?? [] {
                            guard let app = installed[member], details[member]?.hidden != true else { continue }
                            if preview < 9, !append(app, miniature) { return requests }
                            preview += 1
                            if contents.count < 600 { contents.append(app) }
                        }
                    case .empty: break
                    }
                }
            }
        }
        for app in contents {
            if !append(app, pixels) { break }
        }
        return requests
    }
}
