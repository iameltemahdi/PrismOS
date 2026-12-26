import Foundation

struct LauncherState: Codable, Equatable, Sendable {
    static let currentVersion = 3
    var schemaVersion = currentVersion
    var preferences = Preferences()
    var organization = Organization()

    private enum CodingKeys: String, CodingKey { case schemaVersion, preferences, organization, settings, layout }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard [CodingKeys.preferences, .organization, .settings, .layout].contains(where: values.contains)
        else { throw StateError.invalidStructure }
        let version = try values.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        guard version > 0, version <= Self.currentVersion else { throw StateError.unsupportedVersion(version) }
        if version == 1 {
            preferences = try values.decodeIfPresent(Preferences.self, forKey: .settings)
                ?? values.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
            organization = try values.decodeIfPresent(Organization.self, forKey: .layout)
                ?? values.decodeIfPresent(Organization.self, forKey: .organization) ?? Organization()
        } else {
            preferences = try values.decode(Preferences.self, forKey: .preferences)
            organization = try values.decode(Organization.self, forKey: .organization)
        }
        preferences.validate()
        let original = organization
        organization.normalize()
        if version == Self.currentVersion, original != organization {
            throw StateError.invalidStructure
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.currentVersion, forKey: .schemaVersion)
        try values.encode(preferences, forKey: .preferences)
        try values.encode(organization, forKey: .organization)
    }
}

enum StateError: Error { case unsupportedVersion(Int), tooLarge, invalidStructure }

struct StateFile {
    let url: URL

    static func decode(_ data: Data) throws -> LauncherState {
        guard data.count <= 20 * 1024 * 1024 else { throw StateError.tooLarge }
        return try JSONDecoder().decode(LauncherState.self, from: data)
    }

    static func encode(_ state: LauncherState) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        guard data.count <= 20 * 1024 * 1024 else { throw StateError.tooLarge }
        return data
    }

    private func boundedData() throws -> Data {
        let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard attributes.isRegularFile == true else { throw StateError.invalidStructure }
        guard let size = attributes.fileSize, size <= 20 * 1024 * 1024 else { throw StateError.tooLarge }
        return try Data(contentsOf: url)
    }

    func read() throws -> LauncherState { try Self.decode(boundedData()) }

    func imported(apps: [InstalledApp], defaults: Preferences) throws -> LauncherState {
        struct Header: Decodable { let version: Int? }
        let data = try boundedData()
        if let version = try JSONDecoder().decode(Header.self, from: data).version {
            return try ArtcraftImport.decode(data, version: version, apps: apps, defaults: defaults)
        }
        return try Self.decode(data)
    }

    func backup(_ snapshot: LauncherState, preserveUnreadable: Bool) throws {
        let backup = StateFile(url: url.deletingLastPathComponent()
            .appendingPathComponent("Before-\(UUID().uuidString).json"))
        if preserveUnreadable {
            try FileManager.default.copyItem(at: url, to: backup.url)
        } else {
            try backup.write(snapshot)
        }
    }

    func write(_ state: LauncherState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Self.encode(state).write(to: url, options: .atomic)
    }
}
