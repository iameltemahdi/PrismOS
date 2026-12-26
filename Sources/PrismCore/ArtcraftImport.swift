import Foundation

/// Read-only adapter for the two earlier Prismos export formats.
/// Bundle-only references stay dormant until a matching app is discovered.
enum ArtcraftImport {
    private struct Legacy: Decodable {
        let order: [String]
        let hidden: [String]?
    }

    private struct Backup: Decodable {
        let layout: Layout
        let preferences: Options?
    }

    private struct Group: Decodable {
        let title: String
        let members: [String]
    }

    private struct Layout: Decodable {
        let pages: [[String]]
        let folders: [String: Group]
        let names: [String: String]
        let hidden: Set<String>

        func validate() throws {
            let ordered = pages.flatMap { $0 }
            let ids = ordered + folders.values.flatMap(\.members)
            let groups = Set(folders.keys)
            let short: (String) -> Bool = {
                !$0.isEmpty && $0.utf8.count <= 2048 && !$0.contains("\0")
            }
            guard pages.count <= 4096, ids.count <= 50_000, Set(ids).count == ids.count,
                  ids.allSatisfy(short), groups.isSubset(of: Set(ordered)),
                  ids.allSatisfy({ $0.hasPrefix("folder:") == groups.contains($0) }),
                  groups.isDisjoint(with: hidden),
                  folders.values.allSatisfy({ short($0.title) && !$0.members.isEmpty }),
                  names.keys.allSatisfy(short), names.values.allSatisfy(short),
                  hidden.allSatisfy(short) else { throw StateError.invalidStructure }
        }
    }

    private struct Options: Decodable {
        let columns, rows, alignment, appearance, background, shortcut, corner: Int
        let iconSize, labelSize, horizontal, vertical, transparency: Double
        let labels, animate, verticalScroll, reversed, openOnStart, dismiss, menuBar, f4: Bool
        let sources: [String]

        func convert() throws -> Preferences {
            guard Preferences.columnRange.contains(columns), Preferences.rowRange.contains(rows),
                  (0...2).contains(alignment), (0...2).contains(appearance),
                  (0...3).contains(background), (0...5).contains(shortcut), (0...4).contains(corner),
                  sources.count <= 48, sources.allSatisfy(Preferences.validSource) else {
                throw StateError.invalidStructure
            }
            var result = Preferences()
            result.columns = columns
            result.rows = rows
            result.iconSize = iconSize
            result.labelSize = labelSize
            result.horizontalSpacing = horizontal
            result.verticalSpacing = vertical
            result.showLabels = labels
            result.animations = animate
            result.browsing = verticalScroll ? .scroll : .paged
            result.reverseScroll = reversed
            result.openOnStart = openOnStart
            result.closeOnLaunch = dismiss
            result.showMenuBar = menuBar
            result.enableF4 = f4
            result.sources = sources
            result.gridAlignment = [GridAlignment.start, .centered, .end][alignment]
            result.appearance = [Appearance.system, .light, .dark][appearance]
            result.backdrop = [Backdrop.spectrum, .ocean, .graphite, .glass][background]
            result.tintIntensity = transparency
            result.hotCorner = HotCorner.allCases[corner]
            let masks: [UInt32] = [2048, 4096, 6144, 768, 2048]
            result.shortcut = shortcut == 5 ? nil : Shortcut(keyCode: shortcut == 4 ? 37 : 49,
                modifiers: masks[shortcut], key: shortcut == 4 ? "L" : "Space")
            result.validate()
            return result
        }
    }

    static func decode(_ data: Data, version: Int, apps: [InstalledApp], defaults: Preferences) throws -> LauncherState {
        let backup: Backup
        switch version {
        case 1:
            let old = try JSONDecoder().decode(Legacy.self, from: data)
            backup = Backup(layout: Layout(pages: [old.order], folders: [:], names: [:],
                                           hidden: Set(old.hidden ?? [])), preferences: nil)
        case 2: backup = try JSONDecoder().decode(Backup.self, from: data)
        default: throw StateError.unsupportedVersion(version)
        }
        let source = backup.layout
        try source.validate()
        var result = LauncherState()
        result.preferences = try backup.preferences?.convert() ?? defaults
        let capacity = result.preferences.columns * result.preferences.rows
        var byBundle = [String: InstalledApp]()
        for app in apps.sorted(by: { $0.path < $1.path }) {
            if let id = app.bundleID, byBundle[id] == nil { byBundle[id] = app }
        }
        var layout = Organization()
        func resolve(_ id: String) -> String {
            let app = byBundle[id] ?? InstalledApp(name: id, path: "", bundleID: id,
                                                    version: nil, added: nil, modified: nil)
            var details = AppDetails(app)
            details.hidden = source.hidden.contains(id)
            details.nameOverride = source.names[id]
            layout.apps[app.id] = details
            return app.id
        }
        for page in source.pages where !page.isEmpty {
            while layout.order.count % capacity != 0 { layout.order.append(.empty(UUID())) }
            guard layout.order.count + page.count <= 50_000 else { throw StateError.tooLarge }
            for id in page {
                if let group = source.folders[id] {
                    let folder = AppFolder(name: group.title, members: group.members.map(resolve))
                    layout.folders.append(folder)
                    layout.order.append(.folder(folder.id))
                } else {
                    let key = resolve(id)
                    layout.order.append(.app(key))
                }
            }
        }
        for id in source.hidden.union(source.names.keys) where !id.hasPrefix("folder:") {
            _ = resolve(id)
        }
        layout.reconcile(apps)
        result.organization = layout
        return result
    }
}
