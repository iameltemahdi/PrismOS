import Foundation

struct InstalledApp: Identifiable, Codable, Hashable, Sendable {
    let name: String
    let path: String
    let bundleID: String?
    let version: String?
    let added: Date?
    let modified: Date?
    var id: String { Self.identity(path: path, bundleID: bundleID) }
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }

    static func identity(path: String, bundleID: String?) -> String {
        "\(bundleID ?? "")|\(path)"
    }
}

struct AppDetails: Codable, Equatable, Sendable {
    var originalPath: String
    var bundleID: String?
    var nameOverride: String?
    var hidden = false
    var firstSeen = Date()
    var lastOpened: Date?

    init(_ app: InstalledApp, now: Date = Date()) {
        originalPath = app.path
        bundleID = app.bundleID
        firstSeen = now
    }
}

enum Slot: Codable, Hashable, Identifiable, Sendable {
    case app(String)
    case folder(UUID)
    case empty(UUID)

    var id: Self { self }
    var applicationID: String? {
        guard case .app(let id) = self else { return nil }
        return id
    }
}

struct AppFolder: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var members: [String]
}

enum SortMode: String, CaseIterable, Codable, Sendable { case custom, name, added, opened }
enum Browsing: String, CaseIterable, Codable, Sendable { case paged, scroll }
enum Backdrop: String, CaseIterable, Codable, Sendable { case spectrum, ocean, graphite, wallpaper, glass }
enum BackdropTone: String, CaseIterable, Codable, Sendable { case graphite, indigo, frost }
enum Appearance: String, CaseIterable, Codable, Sendable { case system, light, dark }
enum GridAlignment: String, CaseIterable, Codable, Sendable { case centered, start, end }
enum IconStyle: String, CaseIterable, Codable, Sendable {
    case prism
    case searchGrid = "cobalt"
    case colorGrid = "spectrum"
    case classicRocket = "rocket"
    case custom

    static let builtIns = allCases.filter { $0 != .custom }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        if name == "facet" { self = .colorGrid; return }
        guard let style = Self(rawValue: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown icon choice")
        }
        self = style
    }
}
enum Pinch: String, CaseIterable, Codable, Sendable { case off, insideLauncher, globalModified }

struct Shortcut: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32
    var key: String
    static let initial = Shortcut(keyCode: 49, modifiers: 2048, key: "Space")
}

struct Preferences: Codable, Equatable, Sendable {
    static let columnRange = 3...12
    static let rowRange = 2...8
    var columns = 7
    var rows = 5
    var browsing = Browsing.paged
    var sort = SortMode.custom
    var ascending = true
    var backdrop = Backdrop.glass
    var blurWallpaper = true
    var glass = 0.56
    var backdropTone = BackdropTone.graphite
    var tintIntensity = 0.18
    var iconSize = 92.0
    var labelSize = 14.0
    var horizontalSpacing = 12.0
    var verticalSpacing = 8.0
    var showLabels = true
    var gridAlignment = GridAlignment.centered
    var appearance = Appearance.system
    var animations = true
    var animationSpeed = 1.0
    var showMenuBar = true
    var iconStyle = IconStyle.colorGrid
    var shortcut: Shortcut? = .initial
    var enableF4 = false
    var pinch = Pinch.insideLauncher
    var hotCorner: HotCorner? = .off
    var openOnStart = true
    var reverseScroll = false
    var includeAgents = false
    var closeOnLaunch = true
    var sources = [String]()
    var releaseRepository = ""

    static func validSource(_ path: String) -> Bool {
        guard path.hasPrefix("/"), path.count > 1, path.count < 2048, !path.contains("\0"),
            !path.hasPrefix("//"), !path.split(separator: "/").contains("..")
        else { return false }
        let url = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        return path == url.path && !url.pathComponents.contains { $0.lowercased().hasSuffix(".app") }
            && !["/Users", "/Volumes", "/System", "/Library", "/private", NSHomeDirectory()].contains(path)
    }

    mutating func validate() {
        columns = min(Self.columnRange.upperBound, max(Self.columnRange.lowerBound, columns))
        rows = min(Self.rowRange.upperBound, max(Self.rowRange.lowerBound, rows))
        glass = min(1, max(0, glass))
        tintIntensity = min(1, max(0, tintIntensity))
        animationSpeed = min(1.5, max(0.6, animationSpeed))
        iconSize = min(116, max(42, iconSize))
        labelSize = min(20, max(10, labelSize))
        horizontalSpacing = min(36, max(0, horizontalSpacing))
        verticalSpacing = min(24, max(0, verticalSpacing))
        sources = Array(Set(sources.filter(Self.validSource)).sorted().prefix(48))
    }
}


extension Preferences {
    private enum CodingKeys: String, CodingKey {
        case columns, rows, browsing, sort, ascending
        case backdrop, blurWallpaper, glass, backdropTone, tintIntensity, iconSize
        case labelSize, horizontalSpacing, verticalSpacing, showLabels, gridAlignment
        case appearance, animations, animationSpeed, showMenuBar, iconStyle, shortcut
        case enableF4, pinch, hotCorner, closeOnLaunch
        case openOnStart
        case reverseScroll
        case includeAgents
        case sources, releaseRepository
    }

    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        columns = try values.decodeIfPresent(Int.self, forKey: .columns) ?? columns
        rows = try values.decodeIfPresent(Int.self, forKey: .rows) ?? rows
        browsing = try values.decodeIfPresent(Browsing.self, forKey: .browsing) ?? browsing
        sort = try values.decodeIfPresent(SortMode.self, forKey: .sort) ?? sort
        ascending = try values.decodeIfPresent(Bool.self, forKey: .ascending) ?? ascending
        backdrop = try values.decodeIfPresent(Backdrop.self, forKey: .backdrop) ?? backdrop
        blurWallpaper = try values.decodeIfPresent(Bool.self, forKey: .blurWallpaper) ?? blurWallpaper
        glass = try values.decodeIfPresent(Double.self, forKey: .glass) ?? glass
        backdropTone = try values.decodeIfPresent(BackdropTone.self, forKey: .backdropTone) ?? backdropTone
        tintIntensity = try values.decodeIfPresent(Double.self, forKey: .tintIntensity) ?? tintIntensity
        iconSize = try values.decodeIfPresent(Double.self, forKey: .iconSize) ?? iconSize
        labelSize = try values.decodeIfPresent(Double.self, forKey: .labelSize) ?? labelSize
        horizontalSpacing = try values.decodeIfPresent(Double.self, forKey: .horizontalSpacing) ?? horizontalSpacing
        verticalSpacing = try values.decodeIfPresent(Double.self, forKey: .verticalSpacing) ?? verticalSpacing
        showLabels = try values.decodeIfPresent(Bool.self, forKey: .showLabels) ?? showLabels
        gridAlignment = try values.decodeIfPresent(GridAlignment.self, forKey: .gridAlignment) ?? gridAlignment
        appearance = try values.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
        animations = try values.decodeIfPresent(Bool.self, forKey: .animations) ?? animations
        animationSpeed = try values.decodeIfPresent(Double.self, forKey: .animationSpeed) ?? animationSpeed
        showMenuBar = try values.decodeIfPresent(Bool.self, forKey: .showMenuBar) ?? showMenuBar
        iconStyle = try values.decodeIfPresent(IconStyle.self, forKey: .iconStyle) ?? iconStyle
        if values.contains(.shortcut) { shortcut = try values.decodeIfPresent(Shortcut.self, forKey: .shortcut) }
        enableF4 = try values.decodeIfPresent(Bool.self, forKey: .enableF4) ?? enableF4
        pinch = try values.decodeIfPresent(Pinch.self, forKey: .pinch) ?? pinch
        if values.contains(.hotCorner) { hotCorner = try values.decodeIfPresent(HotCorner.self, forKey: .hotCorner) }
        openOnStart = try values.decodeIfPresent(Bool.self, forKey: .openOnStart) ?? openOnStart
        reverseScroll = try values.decodeIfPresent(Bool.self, forKey: .reverseScroll) ?? reverseScroll
        includeAgents = try values.decodeIfPresent(Bool.self, forKey: .includeAgents) ?? includeAgents
        closeOnLaunch = try values.decodeIfPresent(Bool.self, forKey: .closeOnLaunch) ?? closeOnLaunch
        sources = try values.decodeIfPresent([String].self, forKey: .sources) ?? sources
        releaseRepository = try values.decodeIfPresent(String.self, forKey: .releaseRepository) ?? releaseRepository
        validate()
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(columns, forKey: .columns)
        try values.encode(rows, forKey: .rows)
        try values.encode(browsing, forKey: .browsing)
        try values.encode(sort, forKey: .sort)
        try values.encode(ascending, forKey: .ascending)
        try values.encode(backdrop, forKey: .backdrop)
        try values.encode(blurWallpaper, forKey: .blurWallpaper)
        try values.encode(glass, forKey: .glass)
        try values.encode(backdropTone, forKey: .backdropTone)
        try values.encode(tintIntensity, forKey: .tintIntensity)
        try values.encode(iconSize, forKey: .iconSize)
        try values.encode(labelSize, forKey: .labelSize)
        try values.encode(horizontalSpacing, forKey: .horizontalSpacing)
        try values.encode(verticalSpacing, forKey: .verticalSpacing)
        try values.encode(showLabels, forKey: .showLabels)
        try values.encode(gridAlignment, forKey: .gridAlignment)
        try values.encode(appearance, forKey: .appearance)
        try values.encode(animations, forKey: .animations)
        try values.encode(animationSpeed, forKey: .animationSpeed)
        try values.encode(showMenuBar, forKey: .showMenuBar)
        try values.encode(iconStyle, forKey: .iconStyle)
        try values.encode(shortcut, forKey: .shortcut)
        try values.encode(enableF4, forKey: .enableF4)
        try values.encode(pinch, forKey: .pinch)
        try values.encode(hotCorner, forKey: .hotCorner)
        try values.encode(openOnStart, forKey: .openOnStart)
        try values.encode(reverseScroll, forKey: .reverseScroll)
        try values.encode(includeAgents, forKey: .includeAgents)
        try values.encode(closeOnLaunch, forKey: .closeOnLaunch)
        try values.encode(sources, forKey: .sources)
        try values.encode(releaseRepository, forKey: .releaseRepository)
    }
}

struct GridGeometry: Equatable {
    let columns: Int
    let rows: Int
    var capacity: Int { columns * rows }

    init(width: Double, height: Double, preferences: Preferences) {
        columns = max(1, min(preferences.columns, Int(max(0, width) / 64)))
        rows = max(1, min(preferences.rows, Int(max(0, height) / 63)))
    }

    func pageCount(for count: Int) -> Int { max(1, (count + capacity - 1) / capacity) }

    func range(of page: Int, count: Int) -> Range<Int> {
        let start = min(max(0, page), pageCount(for: count) - 1) * capacity
        return start..<min(start + capacity, count)
    }
}

struct LauncherGridMetrics: Equatable {
    let geometry: GridGeometry
    let width: Double
    let height: Double
    let cellWidth: Double
    let cellHeight: Double
    let horizontalSpacing: Double
    let verticalSpacing: Double
    let iconSize: Double

    init(width: Double, height: Double, preferences: Preferences) {
        let availableWidth = max(1, width)
        let availableHeight = max(1, height)
        let geometry = GridGeometry(width: availableWidth, height: availableHeight, preferences: preferences)
        self.geometry = geometry

        // Keep a natural pitch on wide displays. Tight layouts shrink the icons before overflowing.
        let labelHeight = preferences.showLabels ? preferences.labelSize + 12 : 9
        let baseWidth = preferences.iconSize + (preferences.gridAlignment == .centered ? 60 : 36)
        self.width = min(availableWidth, Double(geometry.columns) * (baseWidth + preferences.horizontalSpacing))
        self.height = min(availableHeight, Double(geometry.rows) *
            (preferences.iconSize + labelHeight + 24 + preferences.verticalSpacing))
        horizontalSpacing = min(preferences.horizontalSpacing, self.width / 28)
        verticalSpacing = min(preferences.verticalSpacing, self.height / 30)
        cellWidth = (self.width - Double(geometry.columns - 1) * horizontalSpacing) / Double(geometry.columns)
        cellHeight = (self.height - Double(geometry.rows - 1) * verticalSpacing) / Double(geometry.rows)
        iconSize = max(1, min(preferences.iconSize, cellWidth - 12, cellHeight - labelHeight))
    }
}

enum SearchIndex {
    static func key(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                      locale: .current)
    }

    static func tokens(in query: String) -> [String] {
        key(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    static func score(_ tokens: [String], phrase: String, label: String, original: String, identifier: String) -> Int? {
        if label == phrase || original == phrase { return 0 }
        if label.hasPrefix(phrase) || original.hasPrefix(phrase) { return 1 }
        var needsIdentifier = false
        for token in tokens {
            if label.contains(token) || (label != original && original.contains(token)) { continue }
            guard identifier.contains(token) else { return nil }
            needsIdentifier = true
        }
        return needsIdentifier ? 3 : 2
    }
}

enum HotCorner: String, CaseIterable, Codable, Sendable { case off, topLeft, topRight, bottomLeft, bottomRight }
