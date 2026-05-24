import SwiftUI

struct ContentView: View {
    @StateObject private var appState = AppState()

    var body: some View {
        NavigationSplitView(columnVisibility: $appState.sidebarVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
        } detail: {
            LiveEditorView()
        }
        .navigationSplitViewStyle(.balanced)
        .preferredColorScheme(appState.preferredColorScheme)
        .environmentObject(appState)
        .onAppear {
            appState.loadRootDirectory()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeNewFile)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.createNewFile()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeOpenFolder)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.openFolder()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeSave)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.saveCurrentFile()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeFormat)) { notif in
            guard NSApp.keyWindow == appState.windowRef else { return }
            if let type = notif.object as? MarkdownFormatting {
                appState.applyFormatting(type)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeShowSettings)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.showSettings = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeToggleSidebar)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            switch appState.sidebarVisibility {
            case .detailOnly:
                appState.sidebarVisibility = .all
            default:
                appState.sidebarVisibility = .detailOnly
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeZoom)) { notif in
            guard NSApp.keyWindow == appState.windowRef else { return }
            if let action = notif.object as? String {
                switch action {
                case "in": appState.zoomIn()
                case "out": appState.zoomOut()
                default: appState.zoomReset()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeCloseTab)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            if let id = appState.activeTabId,
               let tab = appState.openTabs.first(where: { $0.id == id }) {
                appState.closeTab(tab)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeSwitchTab)) { notif in
            guard NSApp.keyWindow == appState.windowRef else { return }
            if let index = notif.object as? Int, index < appState.openTabs.count {
                appState.switchToTab(appState.openTabs[index])
            }
        }
        .background(WindowAccessor(appState: appState))
    }
}

/// Captures the NSWindow reference for this view's window
struct WindowAccessor: NSViewRepresentable {
    let appState: AppState

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            appState.windowRef = view.window
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            appState.windowRef = nsView.window
        }
    }
}

#Preview {
    ContentView()
}
