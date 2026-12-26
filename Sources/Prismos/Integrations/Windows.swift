import AppKit
import ApplicationServices

struct WindowEntry: Identifiable {
    let id = UUID()
    let title: String
    let app: NSRunningApplication
    let element: AXUIElement

    static func read() -> [Self] {
        guard AXIsProcessTrusted() else { return [] }
        var entries = [Self]()
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular
            && app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.15)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &value) == .success,
                let windows = value as? [AXUIElement]
            else { continue }
            for window in windows {
                var title: CFTypeRef?
                AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title)
                let text = title as? String ?? ""
                entries.append(
                    Self(title: text.isEmpty ? (app.localizedName ?? "—") : text, app: app, element: window))
            }
        }
        return entries
    }

    func focus() {
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        app.activate(options: [])
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }
}

import SwiftUI
import Combine

/// Window titles are requested only for the lifetime of this view.
struct WindowBrowser: View {
    let controller: AppController
    let close: () -> Void
    @ViewState private var entries: [WindowEntry] = []
    @ViewState private var authorized = false
    @ViewState private var loading = true
    @ViewState private var revision = 0
    @ViewState private var selected = 0

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button(action: close) { Label("Applications", systemImage: "chevron.backward") }
                Spacer()
                Text("Windows").font(.title2.weight(.semibold))
                Spacer()
                Button { revision += 1 } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .disabled(loading)
            }
            if loading {
                Spacer()
                ProgressView().controlSize(.large)
                Spacer()
            } else if !authorized {
                Spacer()
                Image(systemName: "macwindow.on.rectangle").font(.system(size: 40, weight: .light))
                Text("Allow Accessibility to list and focus windows. No screen capture is used.")
                    .multilineTextAlignment(.center)
                Button("Open Accessibility Settings") {
                    controller.dismiss(restore: false, animated: false)
                    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                    if !AXIsProcessTrustedWithOptions([key: true] as CFDictionary),
                       let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }.buttonStyle(.borderedProminent)
                Spacer()
            } else if entries.isEmpty {
                Spacer()
                Text("No open windows").font(.title3)
                Spacer()
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                Button { choose(entry) } label: {
                                    HStack(spacing: 14) {
                                        if let image = entry.app.icon {
                                            Image(nsImage: image).resizable().frame(width: 44, height: 44)
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(verbatim: entry.title).font(.headline).lineLimit(1)
                                            Text(verbatim: entry.app.localizedName ?? "").foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if selected == index { Image(systemName: "return") }
                                    }.padding(10).contentShape(Rectangle())
                                        .background(.white.opacity(selected == index ? 0.16 : 0),
                                                    in: RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain).id(index)
                                .accessibilityAddTraits(index == selected ? .isSelected : [])
                            }
                        }
                    }
                    .onChange(of: selected) { reader.scrollTo(selected) }
                }
            }
        }
        .padding(26).frame(maxWidth: 670, maxHeight: 560)
        .background(GlassPanel(cornerRadius: 28))
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .padding(36)
        .task(id: revision) {
            authorized = AXIsProcessTrusted()
            loading = authorized
            guard authorized else { return }
            let values = await Task.detached(priority: .userInitiated) { WindowEntry.read() }.value
            guard !Task.isCancelled else { return }
            entries = values
            selected = 0
            loading = false
        }
        .onReceive(controller.navigation) { key in
            switch key {
            case .escape: close()
            case .step(_, let y, _): selected = max(0, min(entries.count - 1, selected + y))
            case .open where entries.indices.contains(selected): choose(entries[selected])
            case .refresh: revision += 1
            default: break
            }
        }
    }

    private func choose(_ entry: WindowEntry) {
        controller.dismiss(restore: false, animated: false)
        entry.focus()
    }
}
