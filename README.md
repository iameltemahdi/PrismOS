<p align="center">
  <img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-128@2x.png" alt="PrismOS Color Grid icon" width="112">
</p>
<h1 align="center">PrismOS</h1>
<p align="center">A free, native app launcher for Apple Silicon Macs.</p>
<p align="center">
  <a href="https://github.com/iameltemahdi/PrismOS/releases/latest/download/Prismos.dmg"><strong>Download DMG</strong></a> ·
  <a href="https://github.com/iameltemahdi/PrismOS/releases/latest/download/Prismos.zip">Download ZIP</a> ·
  <a href="https://github.com/iameltemahdi/PrismOS/releases/tag/v1.1.0">Release notes</a> ·
  <a href="LICENSE">MIT license</a>
</p>

![PrismOS showing a seven-column app grid, a Utilities folder and the Spectrum background](docs/screenshots/Launcher.png)

Press **Option–Space**, type part of an app’s name and press **Return**. Search runs locally. Keep your favorites on the first page, group the rest in folders or switch to a scrolling grid.

## Install

Requires **macOS 14 or later** and an **Apple Silicon Mac**.

1. Open the [disk image](https://github.com/iameltemahdi/PrismOS/releases/latest/download/Prismos.dmg) or expand the [ZIP](https://github.com/iameltemahdi/PrismOS/releases/latest/download/Prismos.zip).
2. Quit any running copy, then drag **Prismos.app** to **Applications**.
3. Open Prismos. To keep it in the Dock, right-click its icon and choose **Options → Keep in Dock**.

The downloads use ad hoc signing and have no Apple notarization. macOS may block a downloaded copy. You can also [build from source](#build-and-verify).

## Explore the launcher

| Search results | Open folder |
| --- | --- |
| [![Searching for photo](docs/screenshots/Search.png)](docs/screenshots/Search.png) | [![Utilities folder over the blurred launcher](docs/screenshots/Folder.png)](docs/screenshots/Folder.png) |

| Action | Control |
| --- | --- |
| Show or hide | Option–Space, Dock icon or menu bar icon |
| Find apps | Type or press Command–F. Search includes original names, aliases and bundle IDs. |
| Open | Click or press Return |
| Navigate | Arrow keys. Command–Left and Command–Right change pages outside the text editor. |
| Page | Scroll, swipe, drag empty space or click a page dot |
| Select multiple apps | Command-click, Shift-click, Shift–arrows or Space on a focused tile |
| Create a folder | Select apps and press Command–N, or drop an icon on another icon’s center |
| Reorder | Drop on an icon’s edge. Hold at a screen edge to turn a page. Search results are read-only for drag ordering. |
| Leave a folder | Escape or click outside the glass panel |
| Refresh | Command–R |
| Open Settings | ⌘, or the ellipsis inside Search → Settings |
| Go back | Escape clears selection, folder or search before dismissing |
| Quit | Command–Q |

Right-click an app to rename it inside Prismos, copy its path, reveal it, hide it or organize it. Restore hidden apps under **Settings → Applications → Hidden**. Review eligible apps before moving their bundles to Trash. Prismos leaves application support files in place.

The **Windows** command in the search menu opens an optional window list. Use Up, Down and Return to choose a window. Window titles come from macOS Accessibility only after permission is granted. Prismos does not capture those windows.

## Make it yours

Use **Grid** for layout, spacing, sorting and paging. **Appearance** offers Spectrum, Ocean, Graphite, your wallpaper or a live desktop material. **General** controls the app icon, startup and menu bar. Change the global shortcut, optional F4 key, pinch behavior and corner trigger under **Shortcuts**. If another launcher owns Option–Space, quit that launcher or record a different shortcut.

| App icons and startup | Appearance |
| --- | --- |
| [![General settings with Color Grid selected and the custom icon picker](docs/screenshots/Settings-general.png)](docs/screenshots/Settings-general.png) | [![Appearance and label controls](docs/screenshots/Settings-interface.png)](docs/screenshots/Settings-interface.png) |
| **Grid and spacing** | **Shortcuts** |
| [![Grid size and paging](docs/screenshots/Settings-grid.png)](docs/screenshots/Settings-grid.png) | [![Shortcuts and gestures](docs/screenshots/Settings-shortcuts.png)](docs/screenshots/Settings-shortcuts.png) |
| **Applications** | **About** |
| [![Application visibility](docs/screenshots/Settings-apps.png)](docs/screenshots/Settings-apps.png) | [![Prismos version and build](docs/screenshots/Settings-about.png)](docs/screenshots/Settings-about.png) |

[Download all nine screenshots](https://github.com/iameltemahdi/PrismOS/releases/latest/download/PrismOS-Screenshots.zip) · [Color Grid icon, 1024 px](https://github.com/iameltemahdi/PrismOS/releases/latest/download/PrismOS-Icon.png)

### Use your own icon

Open **Settings → General → App Icon**, click **+** and choose a PNG, JPEG, HEIC, TIFF, WebP or ICNS file. Use **Replace Image** to change it or **Remove Custom Icon** to delete the local copy. You can switch between the four built-in choices without deleting your image.

The chosen art appears in the running app and Dock. Finder uses the signed Color Grid bundle icon. Prismos stores a normalized copy at `~/Library/Application Support/Prismos/CustomIcon.png`. Backups contain your selection. Copy the image separately when moving to another Mac.

## Backups and migration

The current file is `~/Library/Application Support/Prismos/configuration.json`. Prismos keeps the original Prismos.json and PrismLauncher settings separate.

- In **Settings → Advanced**, use **Import earlier Prismos** or **Import PrismLauncher** if the corresponding file exists. Review the replacement prompt. These actions replace the current setup with one earlier setup.
- **Import Layout** keeps current preferences. **Restore Backup** includes settings and scan folders. Neither changes macOS permissions or login registration.
- Before a reset or restore, Prismos saves a separate Before-…json file. Use **Show Configuration in Finder** to find it, then **Restore Backup** to recover it.
- Keep exports private. They contain local paths and application names. Import trusted files only.

## Build and verify

Open **Prismos.xcodeproj** in Xcode 16 or newer and run the **Prismos** scheme. Newer SDKs enable native Liquid Glass search where available. The package manifest builds the model tests only. No package downloads are needed.

~~~sh
swift test
Scripts/check-icons.sh
Scripts/validate-ui.sh
Scripts/build-release.sh
Scripts/archive-source.sh
(cd dist && shasum -a 256 -c SHA256SUMS)
~~~

The icon check uses system applications and a temporary cache. Run the UI script in a logged-in desktop session. It opens and closes a separate test build, captures its own windows and launches a disposable app. It uses a temporary configuration and system apps. The source archive contains the current Git commit and requires a Git checkout. See [Architecture](docs/Architecture.md) and [Contributing](CONTRIBUTING.md) for implementation and release details.

## Privacy and limits

Discovery covers shared, user and system Applications directories plus folders you choose. The launcher runs without App Sandbox for local discovery, watching and explicit Trash actions. No administrator helper, advertising, analytics, accounts, subscription or cloud sync is used. Optional GitHub release checks contact GitHub only on request when a repository is configured. No app lists are sent.

Prismos leaves Apple’s Launchpad database, Dock configuration and system Hot Corners unchanged. Its optional corner trigger runs while Prismos is open. Global gesture delivery depends on macOS. Use a keyboard shortcut for reliable access. Window metadata varies by app. The language catalog includes English and 19 draft translations with English fallback. Some newer controls are English only.

## Credits

Based on PrismLauncher by El Mahdi Tebba and Prismos by the Prismos contributors. Includes the Spectrum background and four built-in icon designs. The app uses system-provided icons at runtime. Application names, trademarks and icons shown in screenshots belong to their respective owners.

[MIT license](LICENSE) · [Changes](CHANGELOG.md) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)
