import SwiftUI

struct ContentView: View {
    @StateObject private var appState = AppState.shared
    @State private var showGlobalSearch = false
    @State private var showQuickOpen = false
    @Environment(\.colorScheme) private var colorScheme

    private var isActiveCommandWindow: Bool {
        guard let window = appState.windowRef else { return false }
        return NSApp.keyWindow == window
    }

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $appState.sidebarVisibility) {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
            } detail: {
                VStack(spacing: 0) {
                    if let notice = appState.externalChangeNotice {
                        HStack {
                            Text(notice)
                            Spacer()
                            Button("Dismiss") { appState.externalChangeNotice = nil }
                        }.padding(8)
                    }
                    if let url = appState.conflictFileURL {
                        HStack {
                            Text("Disk changes need attention: \(url.lastPathComponent)")
                            Spacer()
                        }.padding(8)
                    }
                    if appState.selectedFile?.isDirectory == false {
                        HStack {
                            Spacer()
                            Button(appState.showReview ? "Hide Review" : "Review") {
                                appState.showReview.toggle()
                            }
                        }.padding(8)
                    }
                    if appState.showReview, let url = appState.selectedFile?.url {
                        ReviewPanel(fileURL: url)
                    }
                    LiveEditorView()
                }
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
        .modifier(FileCommandHandlers(appState: appState, colorScheme: colorScheme))
        .modifier(WindowCommandHandlers(
            appState: appState,
            showGlobalSearch: $showGlobalSearch,
            showQuickOpen: $showQuickOpen
        ))
        .background(WindowAccessor(appState: appState))
    }
}

/// 파일·편집 명령 알림 핸들러. body의 모디파이어 체인이 길어
/// 컴파일러 타입체크가 시간 초과되는 것을 막기 위해 분리했다.
private struct FileCommandHandlers: ViewModifier {
    @ObservedObject var appState: AppState
    let colorScheme: ColorScheme

    private var isActiveCommandWindow: Bool {
        guard let window = appState.windowRef else { return false }
        return NSApp.keyWindow == window
    }

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .mdeNewFile)) { _ in
                guard isActiveCommandWindow else { return }
                appState.createNewFile()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeOpenFolder)) { _ in
                guard isActiveCommandWindow else { return }
                appState.openFolder()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeSave)) { _ in
                guard isActiveCommandWindow else { return }
                appState.saveCurrentFile()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeShowFind)) { _ in
                guard isActiveCommandWindow else { return }
                appState.presentFindReplace(showReplace: false)
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeShowFindReplace)) { _ in
                guard isActiveCommandWindow else { return }
                appState.presentFindReplace(showReplace: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeExport)) { notif in
                guard isActiveCommandWindow else { return }
                guard let rawFormat = notif.object as? String,
                      let format = ExportService.Format(rawValue: rawFormat) else { return }

                let suggestedName = appState.selectedFile?.url.deletingPathExtension().lastPathComponent ?? "Document"
                let effectiveScheme = appState.preferredColorScheme ?? colorScheme
                let isDark = effectiveScheme == .dark

                appState.syncEditorContent { markdown in
                    ExportService.export(
                        markdown: markdown,
                        suggestedName: suggestedName,
                        format: format,
                        theme: appState.theme,
                        isDark: isDark
                    )
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeFormat)) { notif in
                guard isActiveCommandWindow else { return }
                guard appState.selectedFile != nil else { return }
                if let type = notif.object as? MarkdownFormatting {
                    appState.applyFormatting(type)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeShowSettings)) { _ in
                guard isActiveCommandWindow else { return }
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
    }
}

/// 창·탐색 명령 알림 핸들러. FileCommandHandlers와 같은 이유로 분리했다.
private struct WindowCommandHandlers: ViewModifier {
    @ObservedObject var appState: AppState
    @Binding var showGlobalSearch: Bool
    @Binding var showQuickOpen: Bool

    private var isActiveCommandWindow: Bool {
        guard let window = appState.windowRef else { return false }
        return NSApp.keyWindow == window
    }

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .mdeToggleSidebar)) { _ in
                guard isActiveCommandWindow else { return }
                switch appState.sidebarVisibility {
                case .detailOnly:
                    appState.sidebarVisibility = .all
                default:
                    appState.sidebarVisibility = .detailOnly
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeZoom)) { notif in
                guard isActiveCommandWindow else { return }
                if let action = notif.object as? String {
                    switch action {
                    case "in": appState.zoomIn()
                    case "out": appState.zoomOut()
                    default: appState.zoomReset()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeCloseTab)) { _ in
                guard isActiveCommandWindow else { return }
                if let id = appState.activeTabId,
                   let tab = appState.openTabs.first(where: { $0.id == id }) {
                    appState.closeTab(tab)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeGlobalSearch)) { _ in
                guard isActiveCommandWindow else { return }
                showQuickOpen = false
                showGlobalSearch = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeQuickOpen)) { _ in
                guard isActiveCommandWindow else { return }
                showGlobalSearch = false
                showQuickOpen = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeToggleFocusMode)) { _ in
                guard isActiveCommandWindow else { return }
                appState.focusMode.toggle()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeSwitchTab)) { notif in
                guard isActiveCommandWindow else { return }
                if let index = notif.object as? Int, index < appState.openTabs.count {
                    appState.switchToTab(appState.openTabs[index])
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .mdeScrollToHeading)) { notif in
                guard isActiveCommandWindow else { return }
                guard let heading = notif.object as? OutlineHeading,
                      let fileURL = appState.selectedFile?.url else { return }
                appState.activeEditorMode = EditorMode.code.rawValue
                appState.revealSearchResult(
                    fileURL: fileURL,
                    selectedRange: NSRange(location: heading.location, length: max(heading.title.utf16.count, 1)),
                    lineNumber: heading.line
                )
            }
    }
}

/// Captures the NSWindow reference for this view's window
struct WindowAccessor: NSViewRepresentable {
    let appState: AppState

    func makeCoordinator() -> Coordinator {
        Coordinator(appState: appState)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            appState.windowRef = view.window
            view.window?.delegate = context.coordinator
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            appState.windowRef = nsView.window
            nsView.window?.delegate = context.coordinator
        }
    }

    final class Coordinator: NSObject, NSWindowDelegate {
        let appState: AppState
        private var isClosingAfterSave = false

        init(appState: AppState) {
            self.appState = appState
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard !isClosingAfterSave else {
                isClosingAfterSave = false
                return true
            }

            appState.saveAllEditedTabs { [weak self, weak sender] success in
                guard success, let self, let sender else { return }
                self.isClosingAfterSave = true
                sender.close()
            }
            return false
        }
    }
}

private struct ReviewPanel: View {
    @EnvironmentObject private var appState: AppState
    let fileURL: URL

    var body: some View {
        let result = appState.reviewChanges(for: fileURL)
        ReviewPanelView(
            changes: result.changes,
            baselineLabel: result.baselineKind ?? "No baseline",
            onRestore: { appState.restoreParagraph($0) },
            onComplete: { appState.markReviewed() },
            onClose: { appState.showReview = false }
        )
        .frame(maxHeight: 320)
        .onAppear { appState.reviewBaselineKind = result.baselineKind }
        .onChange(of: fileURL) { _ in appState.reviewBaselineKind = appState.reviewChanges(for: fileURL).baselineKind }
    }
}
