import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import PrismCore

final class IconTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func app(_ n: Int, modified: TimeInterval = 50) -> InstalledApp {
        InstalledApp(name: "Sample \(n)", path: "/Applications/Sample \(n).app", bundleID: "test.\(n)",
                     version: "1", added: nil, modified: Date(timeIntervalSince1970: modified))
    }

    func testRetiredIconMigratesWithoutResettingOtherPreferences() throws {
        let input = Data(#"{"iconStyle":"facet","columns":9,"showLabels":false}"#.utf8)
        let prefs = try JSONDecoder().decode(Preferences.self, from: input)
        XCTAssertEqual(prefs.iconStyle, .colorGrid)
        XCTAssertEqual(prefs.columns, 9)
        XCTAssertFalse(prefs.showLabels)
        XCTAssertEqual(IconStyle.builtIns, [.prism, .searchGrid, .colorGrid, .classicRocket])
        var state = LauncherState()
        state.preferences.iconStyle = .custom
        XCTAssertEqual(try StateFile.decode(StateFile.encode(state)).preferences.iconStyle, .custom)
    }

    func testPrefetchPrioritizesCurrentPageAndCoversTypicalLibrary() {
        let apps = (0..<149).map { app($0) }
        let plan = IconRequest.plan(slots: apps.map { .app($0.id) }, folders: [],
                                    installed: Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) }),
                                    details: [:], page: 2, capacity: 35, pixels: 184, miniature: 41)
        XCTAssertEqual(plan.prefix(35).map(\.app), Array(apps[70..<105]))
        XCTAssertEqual(Set(plan.map(\.app)), Set(apps))
        XCTAssertEqual(plan.count, apps.count)
    }

    func testPreviewBudgetAndHiddenMembers() {
        let apps = (0..<12).map { app($0) }
        let folder = AppFolder(name: "Tools", members: apps.map(\.id))
        var hidden = AppDetails(apps[2])
        hidden.hidden = true
        let planned = IconRequest.plan(slots: [.folder(folder.id), .empty(UUID())], folders: [folder],
                                      installed: Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) }),
                                      details: [apps[2].id: hidden], page: 0, capacity: 2,
                                      pixels: 184, miniature: 41, budget: 9 * 41 * 41 * 4 + 184 * 184 * 4)
        XCTAssertEqual(planned.map(\.pixels), Array(repeating: 41, count: 9) + [184])
        XCTAssertFalse(planned.contains { $0.app == apps[2] })
        XCTAssertEqual(planned.last?.app, apps[0])
    }

    func testCacheSeparatesSizeAndUpdatesAndRejectsTruncatedData() throws {
        let store = IconRasterStore(directory: directory)
        let file = try XCTUnwrap(store.location(for: app(2), pixels: 41))
        XCTAssertNotEqual(file, store.location(for: app(2), pixels: 184))
        XCTAssertNotEqual(file, store.location(for: app(2, modified: 51), pixels: 41))
        let canvas = try XCTUnwrap(CGContext(data: nil, width: 41, height: 41, bitsPerComponent: 8, bytesPerRow: 41 * 4,
                                            space: IconRasterStore.space, bitmapInfo: IconRasterStore.format.rawValue))
        canvas.setFillColor(red: 1, green: 0.25, blue: 0.3, alpha: 0.9)
        canvas.fill(CGRect(x: 0, y: 0, width: 41, height: 41))
        let original = try XCTUnwrap(canvas.makeImage())
        store.write(original, to: file)
        let loaded = try XCTUnwrap(store.read(file, pixels: 41))
        XCTAssertEqual(loaded.dataProvider?.data as Data?, original.dataProvider?.data as Data?)
        try Data([0,1]).write(to: file)
        XCTAssertNil(store.read(file, pixels: 41))
        store.trim(to: 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testCustomIconSurvivesSourceRemovalAndInvalidReplacement() throws {
        let file = CustomIconFile(url: directory.appendingPathComponent("CustomIcon.png"))
        let origin = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/Artwork/ClassicRocket.png")
        let copy = directory.appendingPathComponent("Photo.png")
        try FileManager.default.copyItem(at: origin, to: copy)
        XCTAssertEqual(try file.install(from: copy).width, 1024)
        try FileManager.default.removeItem(at: copy)
        XCTAssertEqual(try file.read()?.height, 1024)
        let stored = try Data(contentsOf: file.url)
        try Data("Invalid".utf8).write(to: copy)
        XCTAssertThrowsError(try file.install(from: copy))
        XCTAssertEqual(try Data(contentsOf: file.url), stored)
        try file.remove()
        XCTAssertNil(try file.read())
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
    }
}
