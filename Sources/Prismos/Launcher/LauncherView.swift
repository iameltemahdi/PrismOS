import AppKit
import SwiftUI

enum LauncherKey {
    case refresh, newFolder, toggleSelection, escape, open, search, selectAll, step(Int, Int, Bool), page(Int), type(String)
    case pageDrag(Double), pageSnap(Int), pageHorizontal(Int)
    #if DEBUG
    case revealFolder(UUID)
    #endif
}

struct LauncherView: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var surface: LauncherSurface
    let controller: AppController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var searchFocused: Bool
    @ViewState private var matches = [Slot]()
    @ViewState private var completedSearch: SearchRequest?
    @ViewState private var openAfterSearch = false
    @ViewState private var windows = false
    @ViewState private var query = ""
    @ViewState private var page = 0
    @ViewState private var pagePosition = PagePosition()
    @ViewState private var pageAnimationRevision = 0
    @ViewState private var stagedPages = Set<Int>()
    @ViewState private var transitionPages: Set<Int>?
    @ViewState private var focus: Slot?
    @ViewState private var selection = AppSelection()
    @ViewState private var openFolder: UUID?
    @ViewState private var folderOrigin = UnitPoint.center
    @ViewState private var dragSession = LauncherDrag()
    @ViewState private var dragOriginPage: Int?

    private var searching: Bool { query.contains { !$0.isWhitespace } }
    private var request: SearchRequest { SearchRequest(query: query, generation: model.searchGeneration) }
    private var filtering: Bool { searching && completedSearch != request }
    private var prefs: Preferences { model.preferences }
    private var motion: LauncherMotion { LauncherMotion(preferences: prefs, reduceMotion: reduceMotion) }
    private var usesMotion: Bool { motion.isEnabled }
    private var folderMotion: Animation? { motion.animation(.folder) }
    private var pageMotion: Animation? { motion.animation(.page) }

    private var canPage: Bool { prefs.browsing == .paged && !windows && !searching && openFolder == nil }

    private var emptySpaceGesture: EmptySpaceGesture {
        EmptySpaceGesture(paged: canPage, controller: controller, click: handleEmptyClick)
    }

    private var emptySurface: some View {
        Color.clear
            .contentShape(Rectangle())
            .modifier(emptySpaceGesture)
            .accessibilityHidden(true)
    }

    var body: some View {
        GeometryReader { bounds in
            let compact = bounds.size.height < 650
            let headerHeight = (compact ? 70.0 : 96.0) + surface.topInset
            let bottomInset: CGFloat = compact ? 6 : 10
            let occupied = headerHeight + 30 + bottomInset
            let width = max(1, min(1_620, bounds.size.width * (bounds.size.width < 1_000 ? 0.92 : 0.81)))
            let height = max(1, bounds.size.height - occupied)
            let metrics = LauncherGridMetrics(width: width, height: height, preferences: prefs)
            let geometry = metrics.geometry
            let slots = searching ? matches : model.slots
            let maxPage = geometry.pageCount(for: slots.count) - 1
            let activePage = min(page, maxPage)

            ZStack {
                LauncherBackground(preferences: prefs, wallpaper: surface.wallpaper)
                    .modifier(LauncherPresentationLayer(presentation: surface.presentation))
                emptySurface
                ZStack {
                    VStack(spacing: 0) {
                        searchBar.frame(width: min(252, max(1, bounds.size.width - 32)))
                            .padding(.top, surface.topInset + (compact ? 9 : 20))
                            .frame(height: headerHeight, alignment: .top)
                        grid(slots: slots, metrics: metrics, activePage: activePage,
                             gridRegionWidth: width, viewportWidth: bounds.size.width)
                            .frame(width: bounds.size.width, height: height)
                            .allowsHitTesting(!filtering)
                            .animation(motion.animation(.search), value: searching)
                        footer(slots: slots, geometry: geometry, activePage: activePage, displayWidth: bounds.size.width)
                        Spacer(minLength: 0)
                    }
                    .clipped()
                    .blur(radius: openFolder == nil || reduceTransparency ? 0 : 26)
                    .opacity(openFolder == nil ? 1 : (reduceTransparency ? 0 : 0.24))
                    .accessibilityHidden(openFolder != nil || windows)
                    .allowsHitTesting(!windows && openFolder == nil)
                    if windows {
                        Color.black.opacity(0.44).onTapGesture { windows = false }
                        WindowBrowser(controller: controller) { windows = false }
                            .transition(usesMotion ? .opacity : .identity)
                    }
                    if let id = openFolder, let folder = model.folder(id) {
                        folderBackdrop(folder)
                            .transition(usesMotion ? .opacity : .identity)
                            .zIndex(1)
                        folderOverlay(folder, metrics: metrics, bounds: bounds.size)
                            .transition(folderTransition(in: bounds.size))
                            .zIndex(2)
                    }
                }
                .modifier(LauncherPresentationLayer(presentation: surface.presentation, hiddenScale: usesMotion ? 0.955 : 1))
            }
            .onReceive(controller.navigation) { key in
                guard !windows else { return }
                handle(key, slots: slots, geometry: geometry, activePage: activePage, viewportWidth: bounds.size.width)
            }
            .onReceive(controller.didPresent) {
                resetPresentation()
                searchFocused = false
            }
            .onChange(of: canPage ? bounds.size.width : nil, initial: true) {
                controller.configurePaging(width: canPage ? bounds.size.width : nil)
            }
            .onReceive(controller.didDismiss) {
                openAfterSearch = false
                dragSession.end()
                windows = false
            }
            .onChange(of: IconViewport(size: metrics.iconSize, scale: displayScale,
                                       page: prefs.browsing == .paged ? activePage : 0,
                                       capacity: geometry.capacity), initial: true) { _, viewport in
                if metrics.iconSize > 8 { model.prepareIcons(in: viewport) }
            }
            .task(id: request) { [request] in
                guard searching else { return }
                let results = await model.search(request.query)
                guard !Task.isCancelled, request == self.request else { return }
                let slots = results.map { Slot.app($0.id) }
                matches = slots
                completedSearch = request
                focus = slots.first
                if openAfterSearch {
                    openAfterSearch = false
                    if let first = slots.first { activate(first, visible: slots, mouse: false) }
                }
            }
            .onChange(of: slots) {
                if searching, focus == nil || !slots.contains(where: { $0 == focus }) {
                    focus = slots.first
                }
                if !searching, page > maxPage { resetPage(to: maxPage) }
                if let focus, !slots.contains(focus), openFolder == nil { self.focus = nil }
            }
            .onChange(of: geometry) {
                if !searching, page > maxPage { resetPage(to: maxPage) }
            }
            .onChange(of: prefs.browsing) { resetPage(to: 0); focus = nil }
            .onChange(of: model.state.organization.folders.map(\.id)) {
                if let openFolder, model.folder(openFolder) == nil { closeFolder(); focus = nil }
            }
            .onChange(of: prefs.sort) { focus = nil }
        }
        .preferredColorScheme(prefs.appearance == .system ? nil : prefs.appearance == .dark ? .dark : .light)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.72))
                .accessibilityHidden(true)
            TextField("", text: Binding(get: { query }, set: updateQuery),
                      prompt: Text("Search Applications").foregroundStyle(.white.opacity(0.84)))
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .focused($searchFocused)
                .accessibilityLabel(Text("Search Applications"))
                .onSubmit { controller.navigation.send(.open) }
            if !query.isEmpty {
                Button { updateQuery(""); searchFocused = true } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 19, height: 28)
                }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.84))
                .accessibilityLabel(Text("Clear Search"))
            }
            quickActions
        }
        .font(.system(size: 14))
        .padding(.leading, 14).padding(.trailing, 10)
        .frame(height: 38)
        .modifier(LauncherSearchSurface(focused: searchFocused))
    }

    private var quickActions: some View {
        Menu {
            Button("Settings", systemImage: "gearshape") { controller.showSettings() }
            Button("Windows", systemImage: "macwindow.on.rectangle") {
                searchFocused = false
                withAnimation(folderMotion) { windows = true }
            }
            Button("Refresh", systemImage: "arrow.clockwise") { model.refresh() }
            Divider()
            Menu("Sort By") {
                Button {
                    model.sort(.custom, ascending: true)
                } label: {
                    Label("Custom", systemImage: prefs.sort == .custom ? "checkmark" : "arrow.up.arrow.down")
                }
                ForEach([SortMode.name, .added, .opened], id: \.self) { mode in
                    Menu(mode.title) {
                        sortChoice(mode, ascending: true)
                        sortChoice(mode, ascending: false)
                    }
                }
            }
            Picker("Background", selection: model.binding(\.backdrop)) {
                ForEach(Backdrop.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Browsing Style", selection: model.binding(\.browsing)) {
                ForEach(Browsing.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Reorganize Layout…", systemImage: "square.grid.3x3") { controller.reorganizeLayout() }
            if ReleaseVersion.validRepository(controller.repository) {
                Button("Check for Updates…", systemImage: "arrow.clockwise") { controller.checkForUpdates() }
            }
            Divider()
            Button("Quit Prismos", systemImage: "power") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 22, height: 28)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(.white.opacity(0.84))
        .accessibilityLabel(Text("Launcher Options"))
        .help(Text("Launcher Options"))
    }

    private func sortChoice(_ mode: SortMode, ascending: Bool) -> some View {
        let title = mode == .name
            ? (ascending ? String(localized: "A to Z") : String(localized: "Z to A"))
            : (ascending ? String(localized: "Oldest First") : String(localized: "Newest First"))
        let active = prefs.sort == mode && prefs.ascending == ascending
        return Button {
            model.sort(mode, ascending: ascending)
        } label: {
            Label(title, systemImage: active ? "checkmark" : (ascending ? "arrow.up" : "arrow.down"))
        }
    }

    @ViewBuilder
    private func grid(slots: [Slot], metrics: LauncherGridMetrics, activePage: Int,
                      gridRegionWidth: CGFloat, viewportWidth: CGFloat) -> some View {
        let geometry = metrics.geometry
        let alignment: Alignment = prefs.gridAlignment == .start ? .topLeading : prefs.gridAlignment == .end ? .topTrailing : .top
        let paged = prefs.browsing == .paged && !searching

        if slots.isEmpty && filtering {
            Color.clear
        } else if slots.isEmpty, searching || !model.scanning {
            VStack(spacing: 12) {
                Image(systemName: searching ? "magnifyingglass" : "square.grid.3x3")
                    .font(.system(size: 32, weight: .light)).accessibilityHidden(true)
                Text(searching ? "No Applications Found" : "No Applications to Show")
                    .font(.title3.weight(.medium))
                Button(searching ? "Clear Search" : "Manage Applications") {
                    if searching { updateQuery("") } else { controller.showSettings(tab: .apps) }
                }
                .buttonStyle(.bordered)
            }.foregroundStyle(.white)
        } else if slots.isEmpty {
            ProgressView().controlSize(.large).accessibilityLabel(Text("Finding Applications"))
        } else if paged {
            let count = geometry.pageCount(for: slots.count)
            let key = PageContentKey(layout: model.layoutGeneration, icons: model.iconGeneration,
                                     metrics: metrics, focus: focus, selection: selection, running: model.running,
                                     paging: canPage, reduceMotion: reduceMotion, scale: displayScale,
                                     direction: layoutDirection)
            PageViewport(position: pagePosition, page: activePage, pages: renderedPages(around: activePage, count: count),
                         width: viewportWidth, height: metrics.height, rtl: layoutDirection == .rightToLeft) { index in
                StableGridPage(index: index, key: key) {
                    let range = geometry.range(of: index, count: slots.count)
                    LauncherPageGrid(metrics: metrics) {
                        ForEach(slots[range]) { slot in
                            tile(slot, iconSize: metrics.iconSize, width: metrics.cellWidth, height: metrics.cellHeight,
                                 geometry: geometry, visible: slots)
                        }
                        ForEach(0..<(geometry.capacity - range.count), id: \.self) { offset in
                            DropCell(width: metrics.cellWidth, height: metrics.cellHeight, session: dragSession) { slot in
                                moveDrag(slot, to: range.upperBound + offset)
                                return true
                            }
                            .modifier(emptySpaceGesture)
                        }
                    }
                }.equatable()
                .frame(width: gridRegionWidth, alignment: alignment)
            }
            .task(id: PageStaging(count: count, capacity: geometry.capacity, page: activePage)) {
                // A small library can stay mounted. Stagger extra pages after the first frame.
                guard count <= 6, count * geometry.capacity <= 180 else {
                    stagedPages.removeAll()
                    return
                }
                stagedPages.formUnion(neighboringPages(around: activePage, count: count))
                let order = (0..<count).sorted { abs($0 - activePage) < abs($1 - activePage) }
                for index in order where !stagedPages.contains(index) {
                    try? await Task.sleep(for: .milliseconds(110))
                    guard !Task.isCancelled else { return }
                    stagedPages.insert(index)
                }
            }
        } else {
            let columns = Array(repeating: GridItem(.fixed(metrics.cellWidth), spacing: metrics.horizontalSpacing,
                                                    alignment: .top), count: geometry.columns)
            let allowsDrag = !searching
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: metrics.verticalSpacing) {
                        ForEach(slots) { slot in
                            tile(slot, iconSize: metrics.iconSize, width: metrics.cellWidth, height: metrics.cellHeight,
                                 geometry: geometry, visible: slots, allowsDrag: allowsDrag)
                        }
                    }
                    .frame(width: metrics.width)
                    .frame(width: gridRegionWidth, alignment: alignment)
                    .frame(width: viewportWidth)
                    .padding(.bottom, 10)
                    .frame(minHeight: metrics.height, alignment: .top)
                    .background { emptySurface }
                }
                .scrollIndicators(.automatic)
                .onChange(of: query) {
                    if let first = slots.first { proxy.scrollTo(first, anchor: .top) }
                }
                .onChange(of: focus) {
                    if let focus { proxy.scrollTo(focus) }
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ slot: Slot, iconSize: CGFloat, width: CGFloat, height: CGFloat,
                      geometry: GridGeometry, visible: [Slot], folderID: UUID? = nil,
                      allowsDrag: Bool = true) -> some View {
        let hitWidth = min(width, max(iconSize + 34, prefs.labelSize * 9.5))
        switch slot {
        case .app(let id):
            if let app = model.installed[id] {
                TileButton(name: model.name(app), showLabel: prefs.showLabels || folderID != nil, labelSize: prefs.labelSize,
                           selected: selection.ids.contains(id), focused: focus == slot, iconSize: iconSize,
                           hitWidth: hitWidth, running: model.running.contains(app.path), motion: motion,
                           drag: allowsDrag ? { beginDrag(slot) } : nil, finishDrag: dragSession.finishNativeDrag,
                           dragImage: {
                               let pixels = AppIcons.pixels(size: iconSize, scale: displayScale)
                               return model.icons.cachedImage(for: app, pixels: pixels).map {
                                   NSImage(cgImage: $0, size: NSSize(width: iconSize, height: iconSize))
                               }
                           }) {
                    activate(slot, visible: visible, mouse: true)
                } icon: {
                    ApplicationIcon(model: model, app: app, size: iconSize).equatable()
                }
                .accessibilityAction(named: Text("Rename in Prismos")) { controller.promptRename(app) }
                .accessibilityAction(named: Text("Hide")) { model.hide([id], true) }
                .contextMenu {
                    if selection.ids.contains(id), selection.ids.count > 1 {
                        batchMenu(geometry: geometry)
                    } else {
                        appMenu(app, geometry: geometry)
                    }
                }
                .frame(width: width, height: height, alignment: .top)
                .modifier(TileDrop(enabled: allowsDrag, session: dragSession, slot: slot, width: width,
                                   iconSize: iconSize, allowsGrouping: folderID == nil, animation: motion.animation(.hover)) {
                    drop($0, onto: slot, fraction: $1, grouping: $2, folderID: folderID)
                })
            }
        case .folder(let id):
            if let folder = model.folder(id) {
                TileButton(name: folder.name, showLabel: prefs.showLabels, labelSize: prefs.labelSize,
                           selected: false, focused: focus == slot, iconSize: iconSize, hitWidth: hitWidth,
                           running: false, motion: motion, drag: allowsDrag ? { beginDrag(slot) } : nil, finishDrag: dragSession.finishNativeDrag,
                           dragImage: { NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil) }) {
                    activate(slot, visible: visible, mouse: true)
                } icon: {
                    FolderIcon(model: model, folder: folder, size: iconSize).equatable()
                }
                .accessibilityAction(named: Text("Rename Folder")) { controller.promptRename(folder) }
                .accessibilityAction(named: Text("Ungroup")) { model.editOrganization { $0.ungroup(id) } }
                .contextMenu {
                    Button("Open") { showFolder(id) }
                    Button("Rename") { controller.promptRename(folder) }
                    Button("Ungroup") {
                        withAnimation(folderMotion) { model.editOrganization { $0.ungroup(id) } }
                    }
                }
                .frame(width: width, height: height, alignment: .top)
                .modifier(TileDrop(enabled: allowsDrag, session: dragSession, slot: slot, width: width,
                                   iconSize: iconSize, allowsGrouping: true, animation: motion.animation(.hover)) {
                    drop($0, onto: slot, fraction: $1, grouping: $2, folderID: nil)
                })
            }
        case .empty:
            if allowsDrag {
                DropCell(width: width, height: height, session: dragSession) { source in
                    withAnimation(pageMotion) { model.drop(source, target: slot, after: false) }
                    return true
                }
                .modifier(emptySpaceGesture)
            } else {
                Color.clear.frame(width: width, height: height)
            }
        }
    }

    private func beginDrag(_ slot: Slot) {
        dragSession.begin(slot, atEdge: controller.turnPageAtDragEdge,
                                         pointer: controller.launcherPointerAnchor) {
            dragOriginPage = nil
        }
        dragOriginPage = canPage ? page : nil
    }

    private func footer(slots: [Slot], geometry: GridGeometry, activePage: Int, displayWidth: CGFloat) -> some View {
        let count = geometry.pageCount(for: slots.count)
        let available = displayWidth - (selection.ids.isEmpty ? 36 : 340)
        let limit = max(3, min(25, Int(available / 20)))
        let first = max(0, min(activePage - limit / 2, count - limit))
        return ZStack {
            if canPage, count > 1, available >= 60 {
                HStack(spacing: 0) {
                    ForEach(first..<min(count, first + limit), id: \.self) { destination in
                        let active = destination == activePage
                        Button { changePage(destination, count: slots.count, geometry: geometry) } label: {
                            Circle().fill(.white.opacity(active ? 1 : 0.48))
                                .frame(width: active ? 8 : 6, height: active ? 8 : 6)
                                .shadow(color: .black.opacity(0.22), radius: 1, y: 1)
                                .frame(width: 20, height: 28)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("Page \(destination + 1)"))
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .launcherDrop(dragSession) { source in
                            moveDrag(source, to: destination * geometry.capacity)
                            changePage(destination, count: model.slots.count, geometry: geometry)
                            return true
                        }
                    }
                }
                .buttonStyle(.plain)
                .animation(motion.animation(.hover), value: activePage)
                .frame(maxWidth: .infinity, alignment: selection.ids.isEmpty ? .center : .leading)
                .padding(.leading, selection.ids.isEmpty ? 0 : 18)
            }
            if !selection.ids.isEmpty, openFolder == nil {
                batchBar(geometry: geometry)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 18)
            }
        }.frame(height: 30)
    }

    private func folderWidth(for displayWidth: CGFloat) -> CGFloat {
        min(1_620, displayWidth * (displayWidth < 1_000 ? 0.92 : 0.81))
    }

    private func folderColumns(for displayWidth: CGFloat) -> Int {
        max(1, min(prefs.columns, Int(folderWidth(for: displayWidth) / 110)))
    }

    private func folderTransition(in bounds: CGSize) -> AnyTransition {
        guard usesMotion else { return .identity }
        return .scale(scale: 0.84)
            .combined(with: .offset(x: (folderOrigin.x - 0.5) * bounds.width * 0.25,
                                    y: (folderOrigin.y - 0.5) * bounds.height * 0.25))
            .combined(with: .opacity)
    }

    private func folderOverlay(_ folder: AppFolder, metrics: LauncherGridMetrics, bounds: CGSize) -> some View {
        let slots = model.members(folder).map { Slot.app($0.id) }
        let width = folderWidth(for: bounds.width)
        let columns = folderColumns(for: bounds.width)
        let cellWidth = (width - 24) / CGFloat(columns)
        let icon = min(metrics.iconSize, cellWidth - 10)
        let rowHeight = icon + prefs.labelSize + 13
        let rows = max(1, (slots.count + columns - 1) / columns)
        let height = CGFloat(rows) * (rowHeight + 14) - 14 + 40
        let shape = RoundedRectangle(cornerRadius: min(44, width * 0.09), style: .continuous)
        return VStack(spacing: 0) {
            if slots.isEmpty {
                Text("Drop apps on the folder icon in the grid to add them.")
                    .font(.callout).multilineTextAlignment(.center).padding()
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(cellWidth), spacing: 0), count: columns),
                                  spacing: 14) {
                            ForEach(slots) { slot in
                                tile(slot, iconSize: icon, width: cellWidth, height: rowHeight,
                                     geometry: metrics.geometry, visible: slots, folderID: folder.id)
                            }
                        }.padding(.vertical, 20)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: focus) { if let focus { proxy.scrollTo(focus) } }
                }
                .frame(height: min(bounds.height * 0.62, height))
            }
            if !selection.ids.isEmpty {
                batchBar(geometry: metrics.geometry).padding(.bottom, 16)
            }
        }
        .frame(width: width)
        .background {
            ZStack {
                if !reduceTransparency { shape.fill(.ultraThinMaterial) }
                shape.fill(reduceTransparency ? Color(white: 0.28) : .white.opacity(0.17))
            }
            .environment(\.colorScheme, .dark)
            .contentShape(shape)
            .onTapGesture {}
            .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.58), lineWidth: 1 / displayScale).allowsHitTesting(false) }
        .contentShape(shape)
        .overlay(alignment: .top) {
            Text(folder.name)
                .font(.system(size: 26, weight: .regular))
                .lineLimit(1).truncationMode(.tail)
                .shadow(color: .black.opacity(0.40), radius: 3, y: 1)
                .offset(y: -56)
                .allowsHitTesting(false)
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(.white)
        .accessibilityAction(.escape) { closeFolder() }
        .launcherDrop(dragSession, accepts: { slot in
            slot.applicationID.map { !folder.members.contains($0) } ?? false
        }) { slot in
            guard let id = slot.applicationID else { return false }
            withAnimation(folderMotion) { model.editOrganization { $0.move([id], into: folder.id) } }
            return true
        }
    }

    private func folderBackdrop(_ folder: AppFolder) -> some View {
        Button { closeFolder() } label: {
            Rectangle().fill(.black.opacity(reduceTransparency ? 0.72 : 0.32))
                .contentShape(Rectangle())
        }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            .launcherDrop(dragSession, accepts: { slot in
                slot.applicationID.map { folder.members.contains($0) } ?? false
            }) { slot in
                guard let id = slot.applicationID else { return false }
                withAnimation(folderMotion) {
                    model.editOrganization { $0.move([id], to: model.slots.count, installed: model.installed) }
                    closeFolder()
                }
                return true
            }
    }

    @ViewBuilder
    private func appMenu(_ app: InstalledApp, geometry: GridGeometry) -> some View {
        Button("Open") { model.launch(app) }
        Button("Show in Finder") { model.reveal(app) }
        Button("Show in Finder to Add to Dock…") { controller.revealForDock([app]) }
        Button("New Folder…") {
            let selection = orderedSelection()
            controller.promptNewFolder(members: selection.contains(app.id) ? selection : [app.id])
        }
        Menu("Move to") {
            if model.state.organization.folder(containing: app.id) != nil {
                Button("Main Launcher") {
                    model.editOrganization { $0.move([app.id], to: model.slots.count, installed: model.installed) }
                }
            }
            if !model.state.organization.folders.isEmpty {
                Divider()
                ForEach(model.state.organization.folders) { folder in
                    Button(folder.name) { model.editOrganization { $0.move([app.id], into: folder.id) } }
                        .disabled(folder.members.contains(app.id))
                }
            }
            Divider()
            pageMenu([app.id], geometry: geometry)
        }
        Button("Hide") { model.hide([app.id], true) }
        Button("Rename…") { controller.promptRename(app) }
        Divider()
        Button("Copy Application Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(app.path, forType: .string)
        }
        Button("Application Information") { controller.showInfo(app) }
        if model.canReview(app) {
            Button("Review for Removal…", role: .destructive) { controller.showRemoval([app]) }
        }
    }

    @ViewBuilder
    private func pageMenu(_ ids: [String], geometry: GridGeometry, onMove: @escaping () -> Void = {}) -> some View {
        let count = geometry.pageCount(for: model.slots.count)
        ForEach(0..<count, id: \.self) { destination in
            Button("Page \(destination + 1)") {
                model.move(ids, toPage: destination, capacity: geometry.capacity)
                changePage(destination, count: model.slots.count, geometry: geometry)
                onMove()
            }
        }
        Button("New Page") {
            model.move(ids, toPage: count, capacity: geometry.capacity)
            changePage(count, count: model.slots.count, geometry: geometry)
            onMove()
        }
    }

    private func batchBar(geometry: GridGeometry) -> some View {
        let ids = orderedSelection()
        let apps = ids.compactMap { model.installed[$0] }
        return HStack(spacing: 6) {
            Text("\(apps.count) selected")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .padding(.leading, 4)
            Menu {
                moveSelectionMenu(ids, geometry: geometry)
            } label: {
                Text("Move")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Button { model.hide(ids, true); selection.clear() } label: {
                Image(systemName: "eye.slash").frame(width: 29, height: 29)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Hide Selected Applications"))
            .help(Text("Hide Selected Applications"))
            DockDragControl(apps: apps, reveal: { controller.revealForDock(apps) },
                            dragChanged: controller.dockDragChanged)
            Button { controller.showRemoval(apps) } label: {
                Image(systemName: "trash").frame(width: 29, height: 29)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Review Selected for Removal…"))
            .help(Text("Review Selected for Removal…"))
            Button { selection.clear() } label: {
                Image(systemName: "xmark").font(.caption.weight(.semibold)).frame(width: 29, height: 29)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Clear Selection"))
            .help(Text("Clear Selection"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .foregroundStyle(.white)
        .modifier(LauncherSearchSurface(focused: false))
    }

    @ViewBuilder
    private func moveSelectionMenu(_ ids: [String], geometry: GridGeometry) -> some View {
        Button("New Folder from Selection") {
            controller.promptNewFolder(members: ids) { selection.clear() }
        }
        if let openFolder {
            Button("Move to Main Launcher") {
                model.editOrganization { $0.move(ids, to: model.slots.count, installed: model.installed) }
                selection.clear()
            }
            .disabled(model.folder(openFolder) == nil)
        }
        let folders = model.state.organization.folders.filter { $0.id != openFolder }
        if !folders.isEmpty {
            Menu("Move Selected to Folder") {
                ForEach(folders) { folder in
                    Button(folder.name) {
                        model.editOrganization { $0.move(ids, into: folder.id) }
                        selection.clear()
                    }
                }
            }
        }
        Menu("Move Selected to Page") {
            pageMenu(ids, geometry: geometry) {
                if openFolder != nil { closeFolder(); focus = nil }
                selection.clear()
            }
        }
    }

    @ViewBuilder
    private func batchMenu(geometry: GridGeometry) -> some View {
        let ids = orderedSelection()
        let apps = ids.compactMap { model.installed[$0] }
        moveSelectionMenu(ids, geometry: geometry)
        Divider()
        Button("Hide Selected Applications") { model.hide(ids, true); selection.clear() }
        Button("Show in Finder to Add to Dock…") { controller.revealForDock(apps) }
        Button("Review Selected for Removal…", role: .destructive) { controller.showRemoval(apps) }
        Button("Clear Selection") { selection.clear() }
    }
}

private extension LauncherView {
    func activate(_ slot: Slot, visible: [Slot], mouse: Bool) {
        switch slot {
        case .app(let id):
            let flags = mouse ? NSEvent.modifierFlags : []
            if flags.contains(.shift) {
                focus = slot
                selection.extend(to: id, in: visible)
            } else if flags.contains(.command) {
                focus = slot
                selection.toggle(id)
            } else if let app = model.installed[id] {
                if mouse { focus = nil }
                selection.clear(anchor: id)
                model.launch(app)
            }
        case .folder(let id): showFolder(id, fromPointer: mouse)
        case .empty: break
        }
    }

    func orderedSelection() -> [String] {
        let order = model.state.organization.order.flatMap { slot -> [String] in
            if case .folder(let id) = slot { return model.folder(id)?.members ?? [] }
            return slot.applicationID.map { [$0] } ?? []
        }
        return order.filter { selection.ids.contains($0) && model.installed[$0] != nil && !model.isHidden($0) }
    }

    func showFolder(_ id: UUID, fromPointer: Bool = true) {
        folderOrigin = fromPointer ? controller.launcherPointerAnchor() : .center
        searchFocused = false
        selection.clear()
        withAnimation(folderMotion) { openFolder = id; focus = nil }
    }

    func closeFolder() {
        focus = nil
        withAnimation(folderMotion) { openFolder = nil }
        selection.clear()
    }

    func handleEmptyClick() {
        if openFolder != nil {
            closeFolder()
        } else if !selection.ids.isEmpty {
            selection.clear()
            focus = nil
        } else if !query.isEmpty {
            updateQuery("")
            searchFocused = false
        } else {
            controller.dismiss()
        }
    }

    func updateQuery(_ value: String) {
        guard query != value else { return }
        query = value
        openAfterSearch = false
        focus = nil
        if !searching { matches = []; completedSearch = nil }
        selection.clear()
    }

    func resetPresentation() {
        dragSession.end()
        openFolder = nil
        updateQuery("")
        focus = nil
        selection.clear()
        resetPage(to: page)
    }

    func resetPage(to destination: Int) {
        pageAnimationRevision += 1
        withAnimation(nil) {
            transitionPages = nil
            page = destination
            pagePosition.progress = CGFloat(destination)
        }
    }

    func neighboringPages(around page: Int, count: Int) -> Set<Int> {
        Set([page - 1, page, page + 1].filter { (0..<count).contains($0) })
    }

    func renderedPages(around page: Int, count: Int) -> [Int] {
        var indices = transitionPages ?? neighboringPages(around: page, count: count)
        indices.formUnion(stagedPages)
        indices.insert(page)
        if let dragOriginPage { indices.insert(dragOriginPage) }
        return indices.filter { (0..<count).contains($0) }.sorted()
    }

    func changePage(_ next: Int, count: Int, geometry: GridGeometry, resetFocus: Bool = true) {
        let pageCount = geometry.pageCount(for: count)
        let destination = min(max(0, next), pageCount - 1)
        controller.cancelPageScroll()
        guard destination != page || pagePosition.progress != CGFloat(destination) else { return }
        if destination != page, resetFocus { focus = nil }
        let delta = abs(destination - page)
        if delta <= 1, let pageMotion {
            // Keep the visible pages mounted and prepare the next neighbor after settling.
            var indices = transitionPages ?? neighboringPages(around: page, count: pageCount)
            indices.insert(destination)
            transitionPages = indices
            page = destination
            pageAnimationRevision += 1
            let revision = pageAnimationRevision
            withAnimation(pageMotion, completionCriteria: .removed) {
                pagePosition.progress = CGFloat(destination)
            } completion: {
                if revision == pageAnimationRevision { transitionPages = nil }
            }
        } else {
            resetPage(to: destination)
        }
    }

    func handle(_ command: LauncherKey, slots: [Slot], geometry: GridGeometry, activePage: Int, viewportWidth: CGFloat) {
        let folder = openFolder.flatMap(model.folder)
        let visible = folder.map { model.members($0).map { Slot.app($0.id) } } ?? slots
        let isPaged = folder == nil && !searching && prefs.browsing == .paged
        switch command {
        #if DEBUG
        case .revealFolder(let id): showFolder(id, fromPointer: false)
        #endif
        case .escape:
            if folder != nil { closeFolder() }
            else if !selection.ids.isEmpty { selection.clear() }
            else if !query.isEmpty { updateQuery(""); searchFocused = true }
            else { controller.dismiss() }
        case .search:
            if folder != nil { closeFolder() }
            searchFocused = true
        case .type(let value):
            if folder != nil { closeFolder() }
            updateQuery(query + value)
            searchFocused = true
            controller.placeCaretAfterTyping(query)
        case .open:
            if filtering { openAfterSearch = true; return }
            let range = isPaged ? geometry.range(of: activePage, count: visible.count) : visible.indices
            if let current = focus.flatMap({ visible.contains($0) ? $0 : nil })
                ?? visible[range].first(where: { if case .empty = $0 { return false }; return true }) {
                activate(current, visible: visible, mouse: false)
            }
        case .refresh: model.refresh()
        case .toggleSelection:
            if let id = focus?.applicationID { selection.toggle(id) }
        case .newFolder:
            let ids = orderedSelection()
            if !ids.isEmpty {
                controller.promptNewFolder(members: ids) {
                    selection.clear()
                    if openFolder != nil { closeFolder() }
                }
            }
        case .selectAll:
            selection.selectAll(in: visible)
        case .page(let amount):
            if isPaged { changePage(activePage + amount, count: visible.count, geometry: geometry) }
        case .pageHorizontal(let amount), .pageSnap(let amount):
            if isPaged {
                changePage(activePage + (layoutDirection == .rightToLeft ? -amount : amount),
                           count: visible.count, geometry: geometry)
            }
        case .pageDrag(let points):
            guard isPaged, viewportWidth > 0 else { return }
            let logical = layoutDirection == .rightToLeft ? -points : points
            let pageCount = geometry.pageCount(for: visible.count)
            let atEdge = (logical > 0 && activePage == 0)
                || (logical < 0 && activePage + 1 == pageCount)
            let fraction = min(max(logical / viewportWidth, -1), 1) * (atEdge ? 0.22 : 1)
            let progress = CGFloat(activePage) - fraction
            guard pagePosition.progress != progress else { return }
            if let indices = transitionPages {
                let neighbor = activePage + (fraction > 0 ? -1 : 1)
                if fraction != 0, (0..<pageCount).contains(neighbor), !indices.contains(neighbor), !stagedPages.contains(neighbor) {
                    transitionPages?.insert(neighbor)
                }
            }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                pagePosition.progress = progress
            }
        case .step(let x, let y, let extend):
            guard !visible.isEmpty else { return }
            searchFocused = false
            let columnCount = folder == nil ? geometry.columns : folderColumns(for: controller.launcherWidth)
            let horizontal = layoutDirection == .rightToLeft ? -x : x
            let offset = horizontal + y * columnCount
            let previous = focus.flatMap { visible.firstIndex(of: $0) }
            if isPaged, previous == nil, x != 0, y == 0, !extend {
                changePage(activePage + horizontal, count: visible.count, geometry: geometry)
                return
            }
            let start = previous ?? (isPaged ? activePage * geometry.capacity : 0)
            var index = min(max(0, start + (previous == nil ? 0 : offset)), visible.count - 1)
            while case .empty = visible[index] {
                let next = index + (offset < 0 ? -1 : 1)
                guard visible.indices.contains(next) else { return }
                index = next
            }
            if isPaged { changePage(index / geometry.capacity, count: visible.count, geometry: geometry, resetFocus: false) }
            if extend, let id = visible[index].applicationID {
                selection.extend(to: id, in: visible, startingAt: visible[start].applicationID)
            } else {
                selection.clear(anchor: visible[index].applicationID)
            }
            focus = visible[index]
        }
    }

    func drop(_ source: Slot, onto destination: Slot, fraction: CGFloat, grouping: Bool, folderID: UUID?) -> Bool {
        guard source != destination else { return false }
        let after = layoutDirection == .rightToLeft ? fraction < 0.5 : fraction >= 0.5
        return withAnimation(folderID == nil ? pageMotion : folderMotion) {
            if let folderID {
                guard let sourceID = source.applicationID, let target = destination.applicationID else { return false }
                model.editOrganization { $0.reorderMember(sourceID, before: target, in: folderID, after: after) }
            } else if grouping, let sourceID = source.applicationID {
                switch destination {
                case .folder(let id):
                    model.editOrganization { $0.move([sourceID], into: id) }
                case .app(let target):
                    model.editDraggedLayout {
                        $0.createFolder(name: String(localized: "New Folder"), members: [target, sourceID], at: destination)
                    }
                case .empty:
                    model.drop(source, target: destination, after: after)
                }
            } else {
                model.drop(source, target: destination, after: after)
            }
            return true
        }
    }

    func moveDrag(_ slot: Slot, to index: Int) {
        withAnimation(pageMotion) {
            model.editDraggedLayout { $0.moveSlot(slot, to: index, installed: model.installed) }
        }
    }
}

private struct PageStaging: Equatable {
    let count: Int
    let capacity: Int
    let page: Int
}
