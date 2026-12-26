import Foundation

struct LauncherSearch: Sendable {
    enum Scope: CaseIterable, Sendable {
        case all, visible, hidden

        func includes(hidden: Bool) -> Bool {
            self == .all || (self == .hidden) == hidden
        }
    }

    private struct Entry: Sendable {
        let app: InstalledApp
        let displayName: String
        let label: String
        let original: String
        let identifier: String
        let hidden: Bool
    }

    private let entries: [Entry]
    private let discovered: [InstalledApp]
    private let visible: [InstalledApp]

    init(apps: [InstalledApp], details: [String: AppDetails]) {
        discovered = apps
        let records = apps.map { app in
            let customization = details[app.id]
            let displayName = customization?.nameOverride ?? app.name
            return Entry(app: app, displayName: displayName, label: SearchIndex.key(displayName),
                         original: SearchIndex.key(app.name), identifier: SearchIndex.key(app.bundleID ?? ""),
                         hidden: customization?.hidden == true)
        }
        visible = records.filter { !$0.hidden }.map(\.app)
        entries = records.sorted {
            let order = $0.displayName.localizedStandardCompare($1.displayName)
            return order == .orderedSame ? $0.app.path < $1.app.path : order == .orderedAscending
        }
    }

    func matches(_ query: String, scope: Scope = .visible) -> [InstalledApp] {
        let tokens = SearchIndex.tokens(in: query)
        if tokens.isEmpty {
            if scope == .hidden { return entries.filter(\.hidden).map(\.app) }
            return scope == .all ? discovered : visible
        }
        let phrase = tokens.joined(separator: " ")
        var buckets = [[InstalledApp]](repeating: [], count: 4)
        for record in entries where scope.includes(hidden: record.hidden) {
            if Task.isCancelled { return [] }
            if let rank = SearchIndex.score(tokens, phrase: phrase, label: record.label,
                                            original: record.original, identifier: record.identifier) {
                buckets[rank].append(record.app)
            }
        }
        return buckets.flatMap { $0 }
    }
}
