import Foundation

struct DiscoveryResult: Sendable {
    var apps: [InstalledApp] = []
    var unavailable: [String] = []
}

enum ApplicationDiscovery {
    static var defaults: [String] {
        ["/Applications", FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications").path, "/System/Applications"]
    }

    static func scan(roots: [String], excluding exclude: String? = nil,
                     includeAgents: Bool = false) -> DiscoveryResult {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .addedToDirectoryDateKey,
            .creationDateKey, .contentModificationDateKey
        ]
        var result = DiscoveryResult()
        var visited = Set<String>()
        var appsByPath = [String: InstalledApp]()
        let exclude = exclude.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }

        for path in roots {
            let root = URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath()
            var pending = [(root, 0)]
            while let (directory, depth) = pending.popLast() {
                guard visited.count < 2_500, visited.insert(directory.path).inserted else { continue }
                var children: [URL]
                do {
                    children = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants])
                } catch {
                    if depth == 0, !defaults.contains(path) || fm.fileExists(atPath: path) {
                        result.unavailable.append(path)
                    }
                    continue
                }
                // Safari can be a hidden link into a sealed system volume.
                if directory.path == "/Applications" {
                    children.append(directory.appendingPathComponent("Safari.app"))
                }
                for child in children {
                    let values = try? child.resourceValues(forKeys: keys)
                    if child.pathExtension.lowercased() == "app" {
                        let url = child.resolvingSymlinksInPath().standardizedFileURL
                        guard url.path != exclude, appsByPath[url.path] == nil,
                              let bundle = Bundle(url: url),
                              let info = bundle.infoDictionary,
                              isLaunchable(info, at: url, includeAgents: includeAgents),
                              let executable = bundle.executableURL,
                              fm.isExecutableFile(atPath: executable.path) else { continue }
                        let name = localizedName(bundle)
                            ?? fm.displayName(atPath: child.path).removingAppExtension
                        let actual = try? url.resourceValues(forKeys: keys)
                        appsByPath[url.path] = InstalledApp(
                            name: name, path: url.path, bundleID: bundle.bundleIdentifier,
                            version: info["CFBundleShortVersionString"] as? String
                                ?? info["CFBundleVersion"] as? String,
                            added: actual?.addedToDirectoryDate ?? actual?.creationDate,
                            modified: actual?.contentModificationDate
                        )
                    } else if depth < 8, values?.isDirectory == true, values?.isPackage != true,
                              values?.isSymbolicLink != true {
                        pending.append((child, depth + 1))
                    }
                }
            }
        }

        result.apps = appsByPath.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
        return result
    }

    private static func isLaunchable(_ info: [String: Any], at url: URL, includeAgents: Bool) -> Bool {
        func enabled(_ key: String) -> Bool {
            NSString(string: String(describing: info[key] ?? false)).boolValue
        }
        let identifier = info["CFBundleIdentifier"] as? String
        let passwords = url.path == "/System/Applications/Passwords.app" && identifier == "com.apple.Passwords"
        let name = url.deletingPathExtension().lastPathComponent.lowercased()
        guard info["CFBundlePackageType"] as? String == "APPL" || passwords,
              !enabled("LSBackgroundOnly"), !name.hasSuffix(" helper"),
              identifier?.lowercased().hasSuffix(".helper") != true else { return false }
        return includeAgents || !enabled("LSUIElement")
    }

    // Start with familiar tools. Unknown and newly installed apps follow in name order.
    static func initialOrder(_ apps: [InstalledApp]) -> [InstalledApp] {
        let preferred = [
            "Safari", "Mail", "Messages", "FaceTime", "Maps", "Photos", "Calendar",
            "Notes", "Reminders", "Music", "Podcasts", "TV", "Books", "App Store",
            "Weather", "Clock", "Calculator", "Contacts", "Home", "Shortcuts", "System Settings",
            "Freeform", "Preview", "QuickTime Player", "Photo Booth", "FindMy", "Passwords", "Stocks",
            "VoiceMemos", "Journal", "Dictionary", "Font Book", "Terminal", "Activity Monitor", "Disk Utility",
        ]
        let rank = Dictionary(uniqueKeysWithValues: preferred.enumerated().map { ($1, $0) })
        return apps.sorted {
            (rank[$0.url.deletingPathExtension().lastPathComponent] ?? 999)
                < (rank[$1.url.deletingPathExtension().lastPathComponent] ?? 999)
        }
    }

    private static func localizedName(_ bundle: Bundle) -> String? {
        let keys = ["CFBundleDisplayName", "CFBundleName"]
        for info in [bundle.localizedInfoDictionary, bundle.infoDictionary] {
            for key in keys {
                if let name = info?[key] as? String, !name.isEmpty { return name }
            }
        }
        return nil
    }
}

private extension String {
    var removingAppExtension: String {
        lowercased().hasSuffix(".app") ? String(dropLast(4)) : self
    }
}
