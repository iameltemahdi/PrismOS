import Foundation
import XCTest
@testable import PrismCore

final class IntegrationTests: XCTestCase {
    private func app(_ name: String, id: String) -> InstalledApp {
        InstalledApp(name: name, path: "/Applications/\(name).app", bundleID: id,
                     version: "1", added: nil, modified: nil)
    }

    func testLegacyOrderAndLateArrival() throws {
        let data = Data(#"{"version":1,"order":["vendor.tool"],"hidden":["vendor.tool"]}"#.utf8)
        var migrated = try ArtcraftImport.decode(data, version: 1, apps: [], defaults: Preferences())
        let tool = app("Tool", id: "vendor.tool")
        migrated.organization.reconcile([tool])
        XCTAssertEqual(migrated.organization.order, [.app(tool.id)])
        XCTAssertEqual(migrated.organization.apps[tool.id]?.hidden, true)
        XCTAssertEqual(try StateFile.decode(StateFile.encode(migrated)), migrated)
    }

    func testArtcraftPagesFolderAliasAndHiddenItems() throws {
        let data = Data("""
        {"version":2,"layout":{"pages":[["folder:design"],["b"]],
        "folders":{"folder:design":{"title":"Design","members":["a","c"]}},
        "names":{"a":"Sketch"},"hidden":["c"]}}
        """.utf8)
        let apps = ["a","b","c"].map { app($0, id: $0) }
        let migrated = try ArtcraftImport.decode(data, version: 2, apps: apps, defaults: Preferences())
        let org = migrated.organization
        XCTAssertEqual(org.folders.first?.members, [apps[0].id, apps[2].id])
        XCTAssertEqual(org.displayName(of: apps[0]), "Sketch")
        XCTAssertTrue(org.apps[apps[2].id]?.hidden == true)
        XCTAssertEqual(org.order.count, 36)
        XCTAssertEqual(org.order.last, .app(apps[1].id))
        XCTAssertEqual(try StateFile.decode(StateFile.encode(migrated)), migrated)
    }

    func testInvalidArtcraftLayouts() {
        for ids in [#"["a","a"]"#, #"["folder:unknown"]"#, #"[""]"#] {
            let data = Data("""
            {"version":2,"layout":{"pages":[\(ids)],"folders":{},"names":{},"hidden":[]}}
            """.utf8)
            XCTAssertThrowsError(try ArtcraftImport.decode(data, version: 2, apps: [], defaults: Preferences()))
        }
        XCTAssertThrowsError(try ArtcraftImport.decode(Data(), version: 9, apps: [], defaults: Preferences()))
    }

    func testStateIntegrityAndBackup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = StateFile(url: root.appendingPathComponent("config.json"))
        var state = LauncherState()
        state.preferences.reverseScroll = true
        state.preferences.includeAgents = true
        state.preferences.openOnStart = false
        state.preferences.gridAlignment = .end
        try file.write(state)
        try file.backup(state, preserveUnreadable: false)
        try file.write(LauncherState())
        let backup = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("Before-") })
        XCTAssertEqual(try StateFile(url: backup).read(), state)
        state.organization.order = [.app("missing")]
        XCTAssertThrowsError(try StateFile.decode(StateFile.encode(state)))
    }

    func testNameBeforeIdentifierAndHiddenAliases() {
        let a = app("Aardvark", id: "com.vendor.paint")
        let b = app("My Paint", id: "vendor.drawing")
        let c = app("Paint", id: "vendor.colors")
        var details = AppDetails(c)
        details.hidden = true
        let index = LauncherSearch(apps: [a,b,c], details: [c.id: details])
        XCTAssertEqual(index.matches("paint"), [b,a])
        XCTAssertEqual(index.matches("paint", scope: .all), [c,b,a])
        XCTAssertEqual(index.matches("drawing my"), [b])
    }

    func testSourcePolicyAndDefaultOrder() {
        for path in ["/", "/Volumes", "/Library", "/Users", "/tmp/../", "/Foo.app/Contents", "/Foo.APP", "Downloads"] {
            XCTAssertFalse(Preferences.validSource(path))
        }
        XCTAssertTrue(Preferences.validSource("/Volumes/Tools/Applications"))
        let a = app("Notes", id: "notes")
        let b = app("Safari", id: "safari")
        let c = app("Editor", id: "edit")
        XCTAssertEqual(ApplicationDiscovery.initialOrder([a,c,b]), [b,a,c])
    }

    func testHiddenScopeIncludesOnlyHiddenAliasesAndIdentifiers() {
        let visible = app("Reader", id: "public.reader")
        let hidden = app("Editor", id: "example.drawing")
        var details = AppDetails(hidden)
        details.hidden = true
        details.nameOverride = "Reader Pro"
        let index = LauncherSearch(apps: [visible, hidden], details: [hidden.id: details])
        XCTAssertEqual(index.matches("", scope: .hidden), [hidden])
        XCTAssertEqual(index.matches("reader", scope: .hidden), [hidden])
        XCTAssertEqual(index.matches("drawing", scope: .hidden), [hidden])
        XCTAssertEqual(index.matches("reader"), [visible])
        XCTAssertEqual(index.matches("", scope: .all), [visible, hidden])
    }

    func testNewInstallUsesLiveGlassAndRespectsExistingBackground() throws {
        XCTAssertEqual(Preferences().backdrop, .glass)
        var preferences = Preferences()
        preferences.backdrop = .spectrum
        let saved = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: saved).backdrop, .spectrum)
    }

    func testFiveThousandItemSearch() {
        let apps = (0..<5_000).map { app("Editor \($0)", id: "org.test.tool\($0)") }
        let index = LauncherSearch(apps: apps, details: [:])
        let clock = ContinuousClock()
        let start = clock.now
        var total = 0
        for _ in 0..<20 {
            total += index.matches("editor 1234").count
            total += index.matches("tool4000").count
            total += index.matches("missing").count
        }
        XCTAssertEqual(total, 40)
        print("5000 apps, 60 queries, mean \((clock.now - start) / 60)")
    }
}
