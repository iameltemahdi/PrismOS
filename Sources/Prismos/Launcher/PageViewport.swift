import SwiftUI

@MainActor
final class PagePosition: ObservableObject {
    @Published var progress: CGFloat = 0
}

private enum VisiblePageKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var visiblePage: Bool {
        get { self[VisiblePageKey.self] }
        set { self[VisiblePageKey.self] = newValue }
    }
}

/// Geometry, model edits and interaction state affect tile content. Moving the
/// viewport alone should never rebuild every icon, context menu and drag view.
struct PageContentKey: Equatable {
    let layout: Int
    let icons: Int
    let metrics: LauncherGridMetrics
    let focus: Slot?
    let selection: AppSelection
    let running: Set<String>
    let paging: Bool
    let reduceMotion: Bool
    let scale: CGFloat
    let direction: LayoutDirection
}

struct StableGridPage<Content: View>: View, Equatable {
    let index: Int
    let key: PageContentKey
    @ViewBuilder let content: () -> Content

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.index == rhs.index && lhs.key == rhs.key
    }

    var body: some View { content() }
}

struct PageViewport<Content: View>: View {
    let position: PagePosition
    let page: Int
    let pages: [Int]
    let width: CGFloat
    let height: CGFloat
    let rtl: Bool
    @ViewBuilder let content: (Int) -> Content

    var body: some View {
        let stride = width * (rtl ? -1 : 1)
        ZStack(alignment: .top) {
            ForEach(pages, id: \.self) { index in
                content(index)
                    .environment(\.visiblePage, index == page)
                    .frame(width: width, height: height, alignment: .top)
                    .offset(x: CGFloat(index) * stride)
                    .allowsHitTesting(index == page)
                    .accessibilityHidden(index != page)
                    .transition(.identity)
            }
        }
        .frame(width: width, height: height)
        .modifier(PageTranslation(position: position, stride: stride))
        // The full-screen window clips the strip at the display edges.
    }

}

private struct PageTranslation: ViewModifier {
    @ObservedObject var position: PagePosition
    let stride: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: -position.progress * stride)
    }
}

struct LauncherPageGrid: Layout {
    let metrics: LauncherGridMetrics

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: metrics.width, height: metrics.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = metrics.geometry.columns
        let cell = ProposedViewSize(width: metrics.cellWidth, height: metrics.cellHeight)
        for (index, view) in subviews.enumerated() {
            let x = Double(index % columns) * (metrics.cellWidth + metrics.horizontalSpacing)
            let y = Double(index / columns) * (metrics.cellHeight + metrics.verticalSpacing)
            view.place(at: CGPoint(x: bounds.minX + x + metrics.cellWidth / 2, y: bounds.minY + y),
                       anchor: .top, proposal: cell)
        }
    }
}
