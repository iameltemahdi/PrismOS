# PrismOS architecture

Prismos is a native SwiftUI and AppKit launcher. SwiftPM builds the core and its tests, and Xcode builds the app. Both source projects use the MIT license. The repository and the app preserve both copyright notices.

## Design decisions

| Area | PrismLauncher | Artcraft Prismos | Decision |
| --- | --- | --- | --- |
| Lifecycle | NSApplication, full-screen window, Space and display changes | NSPanel, Dock menu, startup option | One AppKit delegate, SwiftUI content and a single preferences model |
| Discovery | Resolves links, checks executability, retains distinct copies | Filters agents, handles Safari and Passwords, curated order | Canonical path plus bundle identity, filtered discovery and curated first grid |
| Search | Token matching, query cache, alias and original | Ranks bundle hits last, highlights first result | One folded index with ranked buckets |
| Grid | Adjacent pages, interactive tracking, native drag, edge dwell | Lazy grid, explicit page arrays, trailing alignment | Keep the interactive viewport and a single ordered slot list |
| Organization | UUID folders, gaps, reversible sorts, hidden and absent items | Anchored selection grouping, keyboard actions | Preserve slot model, adapt keyboard and folder placement |
| Identity | Subdued glass and a floating folder panel | Facet icon, Spectrum, header and sidebar | Use Color Grid as the app icon, retain Spectrum and the Settings sidebar |
| Input | Recordable Carbon shortcut and event-driven gestures | Fixed shortcuts and periodic corner check | One recorder and event monitors, no permanent pointer timer |
| Management | Review sheet, size estimate, multi-select | Running and Apple bundle restrictions | Combine protections with review and confirm |
| Persistence | JSON schemaVersion and atomic saves | JSON version, identifier pages, pre-replacement backup | Translate at import, keep original configurations independent |
| Performance | Bounded asynchronous icon rendering | Synchronous icon lookups inside views | Keep async cache and coalesce scans |
| Optional features | Manual GitHub update lookup | AX title browser, draft strings, accessibility actions | Explicit requests only, no background network |
| Verification | XCTest core and debug window checks | Disposable launch fixture and UI event checks | Test core independently and verify the app on a graphical Mac |

The app target compiles Sources/Prismos and Sources/PrismCore. The latter has a separate SwiftPM test target with no UI dependency. SwiftUI owns transient view state. The main-actor model publishes the library, persists organization and coordinates background work. Imports translate to this model once. The two older application delegates and configuration writers never run side by side.

## Compatibility and design tradeoffs

The new bundle uses com.elmahditebba.Prismos. It starts with a fresh configuration and has explicit import actions for both earlier files in Advanced. No earlier configuration is modified. Prismos reads PrismLauncher schemas 1 and 2 and Artcraft versions 1 and 2. Only the unified schema 3 is written. Layout replacement is confirmed and snapshots the current state first.

A bundle ID in Artcraft does not distinguish multiple installations. Import picks the first path in lexical order and retains other copies as separate applications. Missing identifiers are retained for later reconciliation. Explicit page boundaries become empty slots at the imported grid capacity. Hiding items or changing dimensions can reflow pages. Dimensions and spacing are clamped to the new controls. Language follows macOS. The old per-app language picker is not carried over. The translated catalog is partial and requires review.

The scanner resolves aliases represented by symbolic links, checks executables, stops at packages, excludes background-only bundles and supports menu bar apps by opt-in. It limits recursion to eight levels and 2,500 directories. The current model preserves distinct real installations with the same identifier. File events coalesce, and a new request during a scan schedules one follow-up. A bounded NSCache limits decoded icon storage to a nominal 64 MiB and coalesces in-flight work. The viewport renders nearby pages during gestures. The system schedules animations and the app observes Reduce Motion.

New installations use a live desktop material. Existing background choices and bundled artwork remain available. Settings use native appearance colors. The launcher keeps bright labels and varies the treatment of its backdrop. Window browsing uses Accessibility titles and app icons only. No automatic updater, mandatory cloud service, or third-party runtime was added.

## Icon cache and paging

Prismos prepares icons after discovery, prioritizing the current page and folder thumbnails. It schedules up to three concurrent renders, coalesces matching work and raises the priority of queued icons when their page becomes visible. The speculative plan stops at 600 requests or 44 MiB. The persistent RGBA cache is trimmed toward 96 MiB and keyed by installation path, modification time, version and pixel size. Clear Icon Cache in Advanced invalidates both caches.

A page change moves a shared viewport. Stable page content skips tile reconstruction when its inputs match. Libraries of up to six pages and 180 grid positions can keep the remaining pages mounted after a staggered warm-up. Larger layouts keep neighbors and pages required for an active transition or drag.

## Interaction and search

The header puts Settings and Windows inside a single search menu. The search shortcut still works. The folder grid uses the current icon dimensions, fixed thumbnail positions, a floating title and an independently scrolling panel for large folders. Escape and clicks outside dismiss the panel. Page dots keep a larger invisible hit area for clicks and drops.

AppKit supplies the layer-backed desktop material. SwiftUI blurs and dims the launcher content while a folder is open. Reduce Transparency provides an opaque panel. The display scale and point size determine each icon bitmap and its memory cost. Neighboring pages request icons through the same cache as the visible page.

Scan reconciliation and display order are prepared off the main thread. Concurrent edits cause a fresh scan before publication. Filtering uses an immutable Swift index, checks cancellation and only publishes results for the current query and index generation. An early Return waits for the matching results.

The icon picker imports an image on a background thread. The normalized PNG lives outside the signed bundle. Finder continues to display the bundled Color Grid artwork.

## Validation

Run `swift test` for model behavior and `Scripts/check-icons.sh` for cold and warm cache measurements. The icon benchmark excludes discovery, view composition and display refresh. Use Instruments on a physical Mac to measure swipe frame times. See [Contributing](../CONTRIBUTING.md) for graphical checks and release packaging.
