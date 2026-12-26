# Contributing to Prismos

Use an Apple Silicon Mac and Xcode 16 or newer. The reference build used Xcode 27.3. The project has no external package dependencies. Read the [code of conduct](CODE_OF_CONDUCT.md) and report sensitive issues using the [security policy](SECURITY.md).

## Local development

1. Fork and clone the repository, then create a branch from main.
2. Run **swift test** from the root. Open **Prismos.xcodeproj** for app work or run **./script/build_and_run.sh**. Quit any release copy first to avoid shortcut conflicts and concurrent writes. Export your layout before experimenting with storage.
3. Use **Scripts/validate-ui.sh** on a logged-in Mac for GUI changes. The script prints a temporary path. If a background host cannot bring the window forward, run **Scripts/validate-ui.sh --prepare** and open the printed validation app in Finder. Inspect results.txt for failures.
4. Test keyboard-only navigation, short and long labels, light and dark settings, Reduce Motion and Reduce Transparency. For drag changes, cover center drops, edge insertions, empty slots, folders and page boundaries. Use disposable bundles exclusively for removal tests.
5. Run **Scripts/build-release.sh**. Include test results, limitations and sanitized screenshots in your pull request. Keep personal configurations and local build output out of Git.

## Design conventions

Keep layout and search behavior in Sources/PrismCore. Put AppKit integrations under Sources/Prismos/Integrations and SwiftUI presentation in the corresponding feature folder. Use localized strings and retain English fallback. Review both left-to-right and right-to-left layouts. Use public APIs and keep features offline by default. The artwork generator is Scripts/artwork.sh.

## Preparing a public release

1. Set both version fields in `Config/Shared.xcconfig`. Update the release notes, icon and screenshots. Confirm that the captures contain only the temporary test layout and no personal information.
2. Commit the reviewed changes. From a clean checkout run `Scripts/build-release.sh` and then `Scripts/archive-source.sh`. The second script uses the committed tree for the source, screenshots and 1024 px icon.
3. Run `(cd dist && shasum -a 256 -c SHA256SUMS)`. Check the packaged app on a Mac. Document the signature and notarization status.
4. Tag the tested commit and attach the ZIP, DMG when available, source, icon, screenshots and checksum manifest to a GitHub release. Use an explicit list of files so local backups remain private.

GitHub Actions runs on pushes and pull requests. Main, version tags and manual runs also produce a downloadable build artifact. Publishing a GitHub release is a separate step.

The optional update check defaults to `iameltemahdi/PrismOS`. Forks can set `PRISM_RELEASE_REPOSITORY` when building or change the setting in `Config/Shared.xcconfig`. Release builds use ad hoc signing by default. Developer ID signing and notarization require a separate distribution process.
