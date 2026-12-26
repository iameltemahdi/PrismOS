import AppKit
import ServiceManagement
import SwiftUI

enum SettingsTab: String, CaseIterable {
    case general, interface, grid, shortcuts, apps, advanced, about

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .interface: String(localized: "Appearance")
        case .grid: String(localized: "Grid")
        case .shortcuts: String(localized: "Shortcuts")
        case .apps: String(localized: "Applications")
        case .advanced: String(localized: "Advanced")
        case .about: String(localized: "About")
        }
    }

    var color: Color {
        switch self {
        case .general, .advanced: .gray
        case .interface: .pink
        case .grid, .about: .blue
        case .apps: .orange
        case .shortcuts: .purple
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .interface: "paintpalette.fill"
        case .grid: "square.grid.3x3.fill"
        case .shortcuts: "command"
        case .apps: "square.stack.3d.up.fill"
        case .advanced: "slider.horizontal.3"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var controller: AppController

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(nsImage: controller.brandImage).resizable().frame(width: 44, height: 44)
                    Text(verbatim: "Prismos").font(.system(size: 19, weight: .semibold, design: .rounded))
                }.padding(.leading, 6).padding(.vertical, 14)
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    let selected = controller.settingsTab == tab
                    Button {
                        if controller.recording { controller.cancelRecording() }
                        controller.settingsTab = tab
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: tab.symbol).font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white).frame(width: 24, height: 24)
                                .background(tab.color.gradient, in: RoundedRectangle(cornerRadius: 6))
                            Text(tab.title).lineLimit(2)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9).frame(minHeight: 38)
                        .background(.primary.opacity(selected ? 0.105 : 0), in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
            }
            .padding(.horizontal, 12).frame(width: 196).background(.thinMaterial)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(controller.settingsTab.title).font(.title2.weight(.semibold))
                    .padding(.horizontal, 20).padding(.top, 18).accessibilityAddTraits(.isHeader)
                Group {
                    switch controller.settingsTab {
                    case .general: GeneralSettings(model: model, controller: controller)
                    case .shortcuts: ShortcutSettings(model: model, controller: controller)
                    case .interface: InterfaceSettings(model: model, controller: controller)
                    case .grid: GridSettings(model: model, controller: controller)
                    case .apps: AppsSettings(model: model, controller: controller)
                    case .advanced: AdvancedSettings(model: model, controller: controller)
                    case .about: AboutSettings(controller: controller)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

extension LauncherModel {
    func binding<Value>(_ keyPath: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(get: { self.preferences[keyPath: keyPath] }, set: { self.preference(keyPath, $0) })
    }
}

struct GeneralSettings: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var controller: AppController

    var body: some View {
        Form {
            Section("Launch") {
                Toggle("Start at Login", isOn: Binding(
                    get: { controller.loginStatus == .enabled || controller.loginStatus == .requiresApproval },
                    set: controller.setLoginItem
                ))
                if controller.loginStatus == .requiresApproval {
                    Button("Open Login Items Settings") { controller.openLoginSettings() }
                }
                Toggle("Show launcher on startup", isOn: model.binding(\.openOnStart))
                Toggle("Close Launcher after Opening an App", isOn: model.binding(\.closeOnLaunch))
            }
            Section("Appearance") {
                Toggle("Show Menu Bar Icon", isOn: model.binding(\.showMenuBar))
                Picker("Appearance", selection: model.binding(\.appearance)) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                LabeledContent("App Icon") {
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 7) {
                            ForEach(IconStyle.builtIns, id: \.self) { style in
                                iconChoice(style)
                            }
                            if controller.customIcon != nil {
                                iconChoice(.custom)
                            } else {
                                Button { chooseIcon() } label: {
                                    Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                                        .frame(width: 35, height: 35)
                                        .background {
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                        }
                                        .frame(width: 49, height: 49).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(Text("Choose Custom Icon…"))
                                .accessibilityLabel(Text("Choose Custom Icon…"))
                            }
                        }
                        if controller.customIcon != nil {
                            HStack {
                                Button("Replace Image…") { chooseIcon() }
                                Button("Remove Custom Icon") { controller.updateCustomIcon(.remove) }
                            }.controlSize(.small)
                        }
                    }.disabled(controller.processingIcon)
                }
            }
        }.formStyle(.grouped)
    }

    private func iconChoice(_ style: IconStyle) -> some View {
        let selected = model.preferences.iconStyle == style
        return Button { model.preference(\.iconStyle, style) } label: {
            Image(nsImage: controller.iconImage(for: style) ?? controller.brandImage)
                .resizable().scaledToFit().frame(width: 43, height: 43).padding(3)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 9).fill(Color.accentColor.opacity(0.18))
                    }
                }
        }
        .buttonStyle(.plain)
        .help(style.title)
        .accessibilityLabel(Text(style.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func chooseIcon() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = CustomIconFile.types
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = String(localized: "Use Icon")
        panel.message = String(localized: "Choose an image for Prismos and its Dock icon. A copy stays on this Mac.")
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            controller.updateCustomIcon(.choose(url))
        }
        if let window = NSApp.keyWindow { panel.beginSheetModal(for: window, completionHandler: completion) }
        else { panel.begin(completionHandler: completion) }
    }
}

struct ShortcutSettings: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var controller: AppController

    var body: some View {
        Form {
            Section("Activation") {
                LabeledContent("Hotkey") {
                    HStack {
                        Button(controller.recording ? String(localized: "Press a shortcut…")
                               : model.preferences.shortcut?.display ?? String(localized: "Record Shortcut…")) {
                            controller.beginRecording()
                        }
                        if model.preferences.shortcut != nil {
                            Button { controller.clearShortcut() } label: {
                                Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                            }.buttonStyle(.plain).accessibilityLabel(Text("Clear Shortcut"))
                        }
                    }
                }
                Text(controller.recordingError ?? (controller.recording
                     ? String(localized: "Press Escape to cancel recording.") : controller.hotkeyStatus))
                    .font(.caption).foregroundStyle(controller.recordingError == nil ? Color.secondary : Color.red)
                Toggle("System F4 Key", isOn: model.binding(\.enableF4))
                if model.preferences.enableF4 { Text(controller.f4Status).font(.caption).foregroundStyle(.secondary) }
                Picker("Trackpad", selection: model.binding(\.pinch)) {
                    ForEach(Pinch.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text(controller.gestureStatus).font(.caption).foregroundStyle(.secondary)
                Picker("Hot Corner", selection: Binding(get: { model.preferences.hotCorner ?? .off },
                                                        set: { model.preference(\.hotCorner, $0) })) {
                    ForEach(HotCorner.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if model.preferences.hotCorner != nil, model.preferences.hotCorner != .some(.off) {
                    Text(controller.cornerStatus).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Keyboard") {
                LabeledContent("Search apps", value: "⌘ F")
                LabeledContent("Navigate", value: "← ↑ ↓ →")
                LabeledContent("Open", value: "↩")
                LabeledContent("Select All", value: "⌘ A")
                LabeledContent("New Folder", value: "⌘ N")
                LabeledContent("Refresh", value: "⌘ R")
                LabeledContent("Close", value: "Esc")
            }
        }.formStyle(.grouped)
    }
}

struct GridSettings: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var controller: AppController

    var body: some View {
        Form {
            Section("Layout") {
                Picker("Sort By", selection: model.binding(\.sort)) {
                    ForEach(SortMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if model.preferences.sort != .custom {
                    Picker("Sort Direction", selection: model.binding(\.ascending)) {
                        Text("Ascending").tag(true)
                        Text("Descending").tag(false)
                    }
                }
                Picker("Browsing Style", selection: model.binding(\.browsing)) {
                    ForEach(Browsing.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                if model.preferences.browsing == .paged {
                    Toggle("Reverse page direction", isOn: model.binding(\.reverseScroll))
                }
                LabeledContent("Icon Grid") {
                    HStack(spacing: 8) {
                        gridValue(\.columns, range: Preferences.columnRange, label: "Columns")
                        Text("×").foregroundStyle(.secondary)
                        gridValue(\.rows, range: Preferences.rowRange, label: "Rows")
                    }
                }
                LabeledContent("Grid Presets") {
                    Menu("Choose Preset") {
                        Button("Classic (7 × 5)") { applyGrid(7, 5) }
                        Button("Wide (9 × 5)") { applyGrid(9, 5) }
                        Button("Large Icons (5 × 4)") { applyGrid(5, 4) }
                    }.fixedSize()
                }
                LabeledContent("Spacing Presets") {
                    Menu("Choose Preset") {
                        Button("Compact") { applySpacing(5, 4) }
                        Button("Balanced") { applySpacing(12, 8) }
                        Button("Spacious") { applySpacing(28, 18) }
                    }.fixedSize()
                }
                LabeledContent("Fill Empty Slots") {
                    Button("Reorganize") { controller.reorganizeLayout() }
                }
                Text("Moves apps forward to fill empty slots based on the current row and column layout.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Spacing") {
                Slider(value: model.binding(\.horizontalSpacing), in: 0...36, step: 1) { Text("Horizontal Spacing") }
                Slider(value: model.binding(\.verticalSpacing), in: 0...24, step: 1) { Text("Vertical Spacing") }
                Picker("Grid Alignment", selection: model.binding(\.gridAlignment)) {
                    Text("Centered").tag(GridAlignment.centered)
                    Text("Leading").tag(GridAlignment.start)
                    Text("Trailing").tag(GridAlignment.end)
                }
            }
        }.formStyle(.grouped)
    }

    private func gridValue(_ key: WritableKeyPath<Preferences, Int>, range: ClosedRange<Int>,
                           label: LocalizedStringKey) -> some View {
        HStack(spacing: 3) {
            TextField(label, value: model.binding(key), format: .number)
                .labelsHidden().frame(width: 31).multilineTextAlignment(.trailing)
                .accessibilityLabel(Text(label))
            Stepper(label, value: model.binding(key), in: range).labelsHidden()
                .accessibilityLabel(Text(label))
        }
    }

    private func applyGrid(_ columns: Int, _ rows: Int) {
        model.editPreferences {
            $0.columns = columns
            $0.rows = rows
        }
    }

    private func applySpacing(_ horizontal: Double, _ vertical: Double) {
        model.editPreferences {
            $0.horizontalSpacing = horizontal
            $0.verticalSpacing = vertical
        }
    }

}

struct InterfaceSettings: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var controller: AppController

    var body: some View {
        Form {
            Section("Background") {
                Picker("Type", selection: model.binding(\.backdrop)) {
                    ForEach(Backdrop.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if model.preferences.backdrop == .wallpaper {
                    Toggle("Blur Behind Launcher", isOn: model.binding(\.blurWallpaper))
                }
                if model.preferences.backdrop == .glass || (model.preferences.backdrop == .wallpaper && model.preferences.blurWallpaper) {
                    Slider(value: model.binding(\.glass), in: 0...1) { Text("Glass Intensity") }
                }
                Picker("Glass Tint", selection: model.binding(\.backdropTone)) {
                    Text("Graphite").tag(BackdropTone.graphite)
                    Text("Indigo").tag(BackdropTone.indigo)
                    Text("Frost").tag(BackdropTone.frost)
                }
                Slider(value: model.binding(\.tintIntensity), in: 0...1) { Text("Tint Intensity") }
                LabeledContent("Appearance Presets") {
                    Menu("Choose Preset") {
                        Button("Midnight") { applyLook(.dark, .indigo, blur: 0.78, tint: 0.54) }
                        Button("Graphite") { applyLook(.dark, .graphite, blur: 0.48, tint: 0.32) }
                        Button("Frosted") { applyLook(.light, .frost, blur: 0.68, tint: 0.28) }
                    }.fixedSize()
                }
            }
            Section("Icons and Labels") {
                Slider(value: model.binding(\.iconSize), in: 42...116, step: 1) { Text("Icon Size") }
                Toggle("Show Labels", isOn: model.binding(\.showLabels))
                if model.preferences.showLabels {
                    Slider(value: model.binding(\.labelSize), in: 10...20, step: 1) { Text("Label Size") }
                }
            }
            Section("Motion") {
                Toggle("Animate Transitions", isOn: model.binding(\.animations))
                LabeledContent("Speed") {
                    HStack(spacing: 8) {
                        Slider(value: model.binding(\.animationSpeed), in: 0.6...1.5, step: 0.1)
                            .labelsHidden()
                            .accessibilityLabel(Text("Animation Speed"))
                            .frame(width: 135)
                        Text(model.preferences.animationSpeed, format: .number.precision(.fractionLength(1)))
                            .monospacedDigit()
                        Text("×").accessibilityHidden(true)
                    }
                    .disabled(!model.preferences.animations)
                }
            }
        }.formStyle(.grouped)
    }

    private func applyLook(_ appearance: Appearance, _ tone: BackdropTone, blur: Double, tint: Double) {
        model.editPreferences {
            $0.appearance = appearance
            $0.backdrop = .glass
            $0.backdropTone = tone
            $0.glass = blur
            $0.tintIntensity = tint
        }
    }
}

extension AppController {
    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }
}
