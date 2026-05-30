import SwiftUI

struct ContentView: View {
    @StateObject private var appState = AppState.shared
    @State private var showGlobalSearch = false
    @State private var showQuickOpen = false

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $appState.sidebarVisibility) {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
            } detail: {
                LiveEditorView()
            }
            .navigationSplitViewStyle(.balanced)

            if showGlobalSearch {
                SearchPanelView(isPresented: $showGlobalSearch)
                    .zIndex(1)
            }

            if showQuickOpen {
                QuickOpenView(isPresented: $showQuickOpen)
                    .zIndex(2)
            }
        }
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
        .onReceive(NotificationCenter.default.publisher(for: .mdeShowFind)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.presentFindReplace(showReplace: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeShowFindReplace)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.presentFindReplace(showReplace: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeExport)) { notif in
            guard NSApp.keyWindow == appState.windowRef else { return }
            guard let rawFormat = notif.object as? String,
                  let format = ExportService.Format(rawValue: rawFormat) else { return }

            let suggestedName = appState.selectedFile?.url.deletingPathExtension().lastPathComponent ?? "Document"
            let isDark = appState.preferredColorScheme == .dark || appState.theme.appearance == .dark

            NotificationCenter.default.post(name: .mdeFlushContent, object: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                ExportService.export(
                    markdown: appState.currentContent,
                    suggestedName: suggestedName,
                    format: format,
                    theme: appState.theme,
                    isDark: isDark
                )
            }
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
        .onReceive(NotificationCenter.default.publisher(for: .mdeGlobalSearch)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            showQuickOpen = false
            showGlobalSearch = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeQuickOpen)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            showGlobalSearch = false
            showQuickOpen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdeToggleFocusMode)) { _ in
            guard NSApp.keyWindow == appState.windowRef else { return }
            appState.focusMode.toggle()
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
