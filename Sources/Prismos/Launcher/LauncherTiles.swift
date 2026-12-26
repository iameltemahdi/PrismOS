import AppKit
import SwiftUI

struct TileDrop: ViewModifier {
    enum Target: Equatable {
        case leading, trailing, group
    }

    let enabled: Bool
    let session: LauncherDrag
    let slot: Slot
    let width: CGFloat
    let iconSize: CGFloat
    let allowsGrouping: Bool
    let animation: Animation?
    let commit: (Slot, CGFloat, Bool) -> Bool
    @Environment(\.layoutDirection) private var layoutDirection
    @ViewState private var target: Target?
    @ViewState private var id = UUID()

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .onDrop(of: [LauncherDrag.type], delegate: LauncherDrop(
                    session: session, accepts: { $0 != slot }, update: update, exit: { session.clearHighlight(id) }
                ) { source, point in
                    commit(source, fraction(at: point), target(for: source, at: point) == .group)
                })
                .overlay(alignment: .top) { indicator.allowsHitTesting(false) }
                .animation(animation, value: target)
                .onDisappear { session.clearHighlight(id) }
        } else {
            content
        }
    }

    @ViewBuilder
    private var indicator: some View {
        switch target {
        case .leading, .trailing:
            Capsule().fill(.white.opacity(0.85))
                .frame(width: 3, height: iconSize)
                .frame(maxWidth: .infinity, alignment: target == .leading ? .leading : .trailing)
                .padding(.horizontal, 2)
                .transition(.opacity)
        case .group:
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(6)
                .background(.black.opacity(0.72), in: Circle())
                .frame(width: iconSize, height: iconSize, alignment: .bottomTrailing)
                .transition(.scale(scale: 0.86).combined(with: .opacity))
        case nil:
            EmptyView()
        }
    }

    private func fraction(at point: CGPoint) -> CGFloat { point.x / max(1, width) }

    private func target(for source: Slot, at point: CGPoint) -> Target {
        let fraction = fraction(at: point)
        let centerWidth = min(iconSize * 0.39, width * 0.27)
        if allowsGrouping, source.applicationID != nil,
           abs(point.x - width / 2) <= centerWidth, (0...iconSize + 8).contains(point.y) {
            return .group
        }
        let before = layoutDirection == .rightToLeft ? fraction >= 0.5 : fraction < 0.5
        return before ? .leading : .trailing
    }

    private func update(_ source: Slot, _ point: CGPoint) {
        session.showHighlight(id, clear: clear)
        let next = target(for: source, at: point)
        if target != next { target = next }
    }

    private func clear() { target = nil }

}

struct DropCell: View {
    let width: CGFloat
    let height: CGFloat
    let session: LauncherDrag
    let drop: (Slot) -> Bool
    @ViewState private var hovered = false
    @ViewState private var id = UUID()

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(hovered ? .white.opacity(0.55) : .clear, style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
            .background(.white.opacity(hovered ? 0.08 : 0.001), in: RoundedRectangle(cornerRadius: 18))
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onDrop(of: [LauncherDrag.type], delegate: LauncherDrop(session: session, update: { _, _ in
                session.showHighlight(id) { hovered = false }
                if !hovered { hovered = true }
            }, exit: { session.clearHighlight(id) }) { slot, _ in drop(slot) })
            .onDisappear { session.clearHighlight(id) }
            .accessibilityHidden(true)
    }
}

struct TileButton<Icon: View>: View {
    let name: String
    let showLabel: Bool
    let labelSize: CGFloat
    let selected: Bool
    let focused: Bool
    let iconSize: CGFloat
    let hitWidth: CGFloat
    let running: Bool
    let motion: LauncherMotion
    var drag: (() -> Void)?
    var finishDrag: (() -> Void)?
    var dragImage: (() -> NSImage?)?
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon
    @ViewState private var pressed = false
    @ViewState private var lifted = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                icon()
                    .frame(width: iconSize, height: iconSize)
                    .scaleEffect(motion.isEnabled ? (lifted ? 1.06 : pressed ? 0.95 : focused ? 1.045 : 1) : 1)
                    .animation(motion.animation(.press), value: pressed)
                    .animation(motion.animation(.press), value: lifted)
                    .animation(motion.animation(.hover), value: focused)
                    .overlay(alignment: .bottom) {
                        if running {
                            Circle().fill(.white).frame(width: 4, height: 4)
                                .shadow(radius: 1).accessibilityHidden(true)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color(red: 0.16, green: 0.41, blue: 0.91))
                                .font(.system(size: 15, weight: .semibold))
                                .padding(1)
                                .accessibilityHidden(true)
                        }
                    }
                if showLabel {
                    Text(name).font(.system(size: labelSize, weight: .medium))
                        .lineLimit(1).truncationMode(.tail)
                        .underline(focused)
                        .shadow(color: .black.opacity(0.84), radius: 2, y: 1)
                }
            }
            .padding(.horizontal, 5).padding(.top, 1).padding(.bottom, 3)
            .frame(width: hitWidth)
            .foregroundStyle(.white)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if focused && !showLabel {
                    Capsule().fill(.white).frame(width: 18, height: 2)
                }
            }
        }
        .buttonStyle(LauncherTilePress(animation: motion.animation(.press)))
        .focusEffectDisabled()
        .overlay {
            if let drag, let finishDrag {
                TileMouseDrag(name: name, iconSize: iconSize, click: action, press: { pressed = $0 }, lift: { lifted = $0 },
                              start: drag, finish: finishDrag, dragImage: dragImage ?? { nil })
                    .accessibilityHidden(true)
            }
        }
        .help(name)
        .accessibilityLabel(Text(name))
        .accessibilityValue(running ? Text("Running") : Text(""))
        .accessibilityAddTraits(selected || focused ? .isSelected : [])
    }
}

private struct LauncherTilePress: ButtonStyle {
    let animation: Animation?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(animation != nil && configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.79 : 1)
            .animation(animation, value: configuration.isPressed)
    }
}

struct ApplicationIcon: View, Equatable {
    let icons: AppIcons
    let app: InstalledApp
    let size: CGFloat
    let generation: Int
    @Environment(\.displayScale) private var displayScale
    @ViewState private var loaded: (revision: IconRevision, image: CGImage)?

    init(model: LauncherModel, app: InstalledApp, size: CGFloat) {
        self.init(icons: model.icons, app: app, size: size, generation: model.iconGeneration)
    }

    init(icons: AppIcons, app: InstalledApp, size: CGFloat, generation: Int) {
        self.icons = icons
        self.app = app
        self.size = size
        self.generation = generation
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.icons === rhs.icons && lhs.app == rhs.app && lhs.size == rhs.size && lhs.generation == rhs.generation
    }

    var body: some View {
        let pixels = AppIcons.pixels(size: size, scale: displayScale)
        let revision = IconRevision(app: app, generation: generation, pixels: pixels)
        let current = loaded?.revision == revision ? loaded?.image : icons.cachedImage(for: app, pixels: pixels)
        Group {
            if let current {
                Image(decorative: current, scale: displayScale).resizable()
            } else {
                PendingIcon(icons: icons, app: app, size: size, pixels: pixels,
                            fallback: loaded?.revision.app == app ? loaded?.image : nil) { image in
                    loaded = (revision, image)
                }.id(generation)
            }
        }
        .frame(width: max(1, size), height: max(1, size))
        .accessibilityHidden(true)
    }

    private struct IconRevision: Equatable {
        let app: InstalledApp
        let generation: Int
        let pixels: Int
    }
}

// Only cache misses observe page visibility. Cached tiles keep the same image
// subtree throughout a swipe, even while the active page changes.
private struct PendingIcon: View {
    let icons: AppIcons
    let app: InstalledApp
    let size: CGFloat
    let pixels: Int
    let fallback: CGImage?
    let ready: (CGImage) -> Void
    @Environment(\.visiblePage) private var visible
    private struct Load: Equatable {
        let app: InstalledApp
        let pixels: Int
        let visible: Bool
    }

    var body: some View {
        Group {
            if let fallback {
                Image(decorative: fallback, scale: 1).resizable()
            } else {
                Image(systemName: "app").resizable().scaledToFit().padding(size * 0.20)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .task(id: Load(app: app, pixels: pixels, visible: visible)) {
            guard !Task.isCancelled,
                  let image = await icons.image(for: app, pixels: pixels, priority: visible ? .veryHigh : .normal),
                  !Task.isCancelled else { return }
            ready(image)
        }
    }
}

struct FolderIcon: View, Equatable {
    let icons: AppIcons
    let items: [InstalledApp]
    let generation: Int
    let size: CGFloat

    init(model: LauncherModel, folder: AppFolder, size: CGFloat) {
        icons = model.icons
        items = Array(model.members(folder).prefix(9))
        generation = model.iconGeneration
        self.size = size
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.icons === rhs.icons && lhs.items == rhs.items && lhs.size == rhs.size && lhs.generation == rhs.generation
    }

    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let side = size * 0.82
        let miniature = IconRequest.thumbnailSize(for: size)
        let gap = side * 0.012
        let shape = RoundedRectangle(cornerRadius: side * 0.255, style: .continuous)
        ZStack {
            // The desktop is already blurred. Share that material across thumbnails.
            shape.fill(opaque ? Color(white: 0.38) : .white.opacity(0.24))
            shape.strokeBorder(.white.opacity(0.50), lineWidth: 1 / displayScale)
            if items.isEmpty {
                Image(systemName: "folder").font(.system(size: size * 0.35, weight: .light))
                    .foregroundStyle(.white.opacity(0.76))
            } else {
                Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            ForEach(0..<3, id: \.self) { column in
                                let index = row * 3 + column
                                if index < items.count {
                                    ApplicationIcon(icons: icons, app: items[index], size: miniature,
                                                    generation: generation).equatable()
                                } else {
                                    Color.clear.frame(width: miniature, height: miniature)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct GlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.68 : 0.90))
            .background(.white.opacity(configuration.isPressed ? 0.22 : 0.09), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1) }
    }
}
