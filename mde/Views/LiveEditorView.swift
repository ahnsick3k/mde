import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

enum EditorMode: Int, CaseIterable {
    case edit = 0
    case code = 1
    case split = 2

    var icon: HeroIconName {
        switch self {
        case .edit: return .pencil
        case .code: return .codeBracket
        case .split: return .viewColumns
        }
    }

    var label: String {
        switch self {
        case .edit: return "Edit"
        case .code: return "Code"
        case .split: return "Split"
        }
    }
}

struct LiveEditorView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var editorMode: EditorMode = .edit
    @State private var floatingMenuPosition: CGFloat? = nil
    @State private var isFloatingMenuExpanded = false
    @State private var cursorLineRect: CGRect = .zero

    private var currentFileDirectoryURL: URL? {
        appState.selectedFile?.url.deletingLastPathComponent()
    }

    private var isDarkMode: Bool {
        (appState.preferredColorScheme ?? colorScheme) == .dark
    }

    var body: some View {
        VStack(spacing: 0) {
            if !appState.openTabs.isEmpty {
                TabBarView()
                    .frame(height: 38)
            } else {
                HStack {
                    Text("No file selected")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(Color(nsColor: .windowBackgroundColor))
            }

            Divider()

            if let file = appState.selectedFile, !file.isDirectory {
                ZStack(alignment: .top) {
                    editorContent(for: file)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    if appState.isFindBarVisible {
                        FindReplaceView()
                            .environmentObject(appState)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
            } else {
                EmptyEditorStateView()
                    .environmentObject(appState)
            }

            StatusBarView()
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Picker("", selection: Binding(
                    get: { appState.preferredColorScheme == .dark ? 1 : 0 },
                    set: { val in
                        let isDark = val == 1
                        appState.preferredColorScheme = isDark ? .dark : .light
                        appState.theme.appearance = isDark ? .dark : .light
                    }
                )) {
                    Text("Light").tag(0)
                    Text("Dark").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 110)

                Picker("", selection: Binding(
                    get: { editorMode },
                    set: { newMode in
                        editorMode = newMode
                        appState.defaultEditorMode = newMode.rawValue
                    }
                )) {
                    ForEach(EditorMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 180)

                Button {
                    appState.focusMode.toggle()
                } label: {
                    HStack(spacing: 6) {
                        HeroIcon(.eye, size: 15)
                        Text("Focus")
                    }
                }
                .help("Toggle Focus Mode")
            }
        }
        .onAppear {
            editorMode = EditorMode(rawValue: appState.defaultEditorMode) ?? .edit
            appState.activeEditorMode = editorMode.rawValue
        }
        .onChange(of: floatingMenuPosition) { _ in
            isFloatingMenuExpanded = false
        }
        .onChange(of: appState.pendingEditorFocus) { request in
            if request != nil {
                editorMode = .code
            }
        }
        .onChange(of: editorMode) { newMode in
            appState.activeEditorMode = newMode.rawValue
        }
    }

    @ViewBuilder
    private func editorContent(for file: FileItem) -> some View {
        ZStack(alignment: .topLeading) {
            Color(nsColor: .textBackgroundColor)
                .ignoresSafeArea()

            switch editorMode {
            case .edit:
                WYSIWYGEditor(
                    markdown: $appState.currentContent,
                    theme: appState.theme,
                    formattingAction: $appState.formattingAction,
                    isDark: isDarkMode,
                    focusMode: appState.focusMode,
                    zoomLevel: appState.zoomLevel,
                    baseURL: currentFileDirectoryURL,
                    isFindPresented: appState.isFindBarVisible,
                    findQuery: appState.findQuery,
                    replaceText: appState.replaceQuery,
                    isFindCaseSensitive: appState.isFindCaseSensitive,
                    findActionRequest: appState.findActionRequest,
                    onFindResult: appState.updateFindResults
                )
            case .code:
                RawCodeEditor(
                    text: $appState.currentContent,
                    theme: appState.theme,
                    formattingAction: $appState.formattingAction,
                    focusRequest: $appState.pendingEditorFocus,
                    zoomLevel: appState.zoomLevel,
                    isDark: isDarkMode,
                    focusMode: appState.focusMode,
                    isFindPresented: appState.isFindBarVisible,
                    findQuery: appState.findQuery,
                    replaceText: appState.replaceQuery,
                    isFindCaseSensitive: appState.isFindCaseSensitive,
                    findActionRequest: appState.findActionRequest,
                    onFindResult: appState.updateFindResults
                )
            case .split:
                HSplitView {
                    RawCodeEditor(
                        text: $appState.currentContent,
                        theme: appState.theme,
                        formattingAction: $appState.formattingAction,
                        focusRequest: $appState.pendingEditorFocus,
                        zoomLevel: appState.zoomLevel,
                        isDark: isDarkMode,
                        focusMode: appState.focusMode,
                        isFindPresented: appState.isFindBarVisible,
                        findQuery: appState.findQuery,
                        replaceText: appState.replaceQuery,
                        isFindCaseSensitive: appState.isFindCaseSensitive,
                        findActionRequest: appState.findActionRequest,
                        onFindResult: appState.updateFindResults
                    )
                    .frame(minWidth: 320)

                    MarkdownRenderedPreview(
                        text: appState.currentContent,
                        theme: appState.theme,
                        zoomLevel: appState.zoomLevel,
                        baseURL: currentFileDirectoryURL
                    )
                    .frame(minWidth: 320)
                }
            }

            if editorMode != .edit, let yPos = floatingMenuPosition {
                FloatingInsertMenu(
                    isExpanded: $isFloatingMenuExpanded,
                    yPosition: yPos,
                    onInsert: { insertType in
                        handleInsert(insertType)
                        isFloatingMenuExpanded = false
                    }
                )
            }

        }
    }

    private func handleInsert(_ type: InsertType) {
        switch type {
        case .text:
            appState.applyFormatting(.heading2)
        case .photo:
            insertPhoto()
        case .code:
            appState.applyFormatting(.codeBlock)
        case .divider:
            appState.applyFormatting(.horizontalRule)
        }
    }

    private func insertPhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }
        appState.currentContent.append(markdownForInsertedImage(at: sourceURL))
    }

    private func markdownForInsertedImage(at sourceURL: URL) -> String {
        guard let fileURL = appState.selectedFile?.url, !fileURL.hasDirectoryPath else {
            showImageWarning("No file is open, so the image link uses an absolute path.")
            return "\n![image](\(sourceURL.path))\n"
        }

        do {
            let relativePath = try copyImageIntoAssets(sourceURL: sourceURL, nextTo: fileURL)
            return "\n![image](\(relativePath))\n"
        } catch {
            showImageWarning("Couldn't copy the image into an assets folder. Using an absolute path instead.")
            return "\n![image](\(sourceURL.path))\n"
        }
    }

    private func copyImageIntoAssets(sourceURL: URL, nextTo fileURL: URL) throws -> String {
        let fileManager = FileManager.default
        let assetsURL = fileURL.deletingLastPathComponent().appendingPathComponent("assets", isDirectory: true)
        try fileManager.createDirectory(at: assetsURL, withIntermediateDirectories: true)

        if sourceURL.deletingLastPathComponent().standardizedFileURL == assetsURL.standardizedFileURL {
            return "assets/\(sourceURL.lastPathComponent)"
        }

        let destinationURL = uniqueAssetURL(for: sourceURL.lastPathComponent, in: assetsURL)
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        return "assets/\(destinationURL.lastPathComponent)"
    }

    private func uniqueAssetURL(for fileName: String, in assetsURL: URL) -> URL {
        let fileManager = FileManager.default
        let ext = (fileName as NSString).pathExtension
        let baseName = (fileName as NSString).deletingPathExtension
        var candidateURL = assetsURL.appendingPathComponent(fileName)
        var suffix = 1

        while fileManager.fileExists(atPath: candidateURL.path) {
            let nextName = ext.isEmpty ? "\(baseName)-\(suffix)" : "\(baseName)-\(suffix).\(ext)"
            candidateURL = assetsURL.appendingPathComponent(nextName)
            suffix += 1
        }

        return candidateURL
    }

    private func showImageWarning(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Image Inserted With Absolute Path"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

struct EmptyEditorStateView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 2) {
                Text("MDE")
                    .font(.system(size: 76, weight: .bold))
                    .foregroundColor(.primary)
            }

            HStack(spacing: 10) {
                Button {
                    appState.createNewFile()
                } label: {
                    EmptyStateActionLabel(title: "Create New File", shortcut: "⌘⇧N", icon: .pencilSquare)
                }
                .buttonStyle(EmptyStatePrimaryButtonStyle())

                Button {
                    appState.openFolder()
                } label: {
                    EmptyStateActionLabel(title: "Open Folder", shortcut: "⌘⇧O", icon: .folderPlus)
                }
                .buttonStyle(EmptyStateSecondaryButtonStyle())
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Recent Files")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                }

                if appState.recentFiles.isEmpty {
                    EmptyRecentFilesPlaceholder()
                } else {
                    VStack(spacing: 4) {
                        ForEach(Array(appState.recentFiles.prefix(5)), id: \.path) { url in
                            Button {
                                appState.openRecentFile(url)
                            } label: {
                                RecentFileRow(url: url)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(width: 430, alignment: .leading)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

private struct EmptyStateActionLabel: View {
    let title: String
    let shortcut: String
    let icon: HeroIconName

    var body: some View {
        HStack(spacing: 9) {
            HeroIcon(icon, size: 17)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(shortcut)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 156, height: 42)
        .contentShape(Rectangle())
    }
}

private struct EmptyStatePrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.accentColor.opacity(configuration.isPressed ? 0.82 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
    }
}

private struct EmptyStateSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.primary)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(configuration.isPressed ? 0.7 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct EmptyRecentFilesPlaceholder: View {
    var body: some View {
        HStack(spacing: 10) {
            HeroIcon(.folder, size: 16)
                .foregroundColor(.secondary)
                .frame(width: 22, height: 22)
            Text("No recent files")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        )
    }
}

private struct RecentFileRow: View {
    let url: URL

    var body: some View {
        HStack(spacing: 10) {
            HeroIcon(.documentText, size: 16)
                .foregroundColor(.accentColor)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(url.deletingLastPathComponent().path)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

// MARK: - Tab Bar

struct TabBarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(appState.openTabs) { tab in
                    TabItemView(tab: tab)
                }
            }
            .padding(2)
        }
        .frame(height: 38)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct TabItemView: View {
    @EnvironmentObject var appState: AppState
    let tab: OpenTab
    @State private var isHovered = false
    @State private var isRenaming = false
    @State private var renameText = ""

    private var isActive: Bool {
        appState.activeTabId == tab.id
    }

    var body: some View {
        HStack(spacing: 4) {
            HeroIcon(tab.file.icon, size: 12)
                .foregroundColor(.secondary)

            if isRenaming {
                TextField("", text: $renameText, onCommit: {
                    commitRename()
                })
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .frame(minWidth: 60, maxWidth: 200)
                .onExitCommand { isRenaming = false }
            } else {
                Text(tab.file.name)
                    .font(.system(size: 11, weight: isActive ? .medium : .regular))
                    .lineLimit(1)
            }

            if tab.isEdited {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 5, height: 5)
            }

            // Close button
            HeroIcon(.xMark, size: 11)
                .foregroundColor(.secondary)
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
                .onTapGesture { appState.closeTab(tab) }
                .opacity(isHovered || isActive ? 1 : 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isActive ? Color.accentColor.opacity(0.12) :
                      isHovered ? Color.primary.opacity(0.04) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) {
            renameText = tab.file.name
            isRenaming = true
        }
        .onTapGesture(count: 1) { appState.switchToTab(tab) }
    }

    private func commitRename() {
        isRenaming = false
        let newName = renameText.trimmingCharacters(in: .whitespaces)
        guard !newName.isEmpty, newName != tab.file.name else { return }
        appState.renameFile(tab.file, to: newName)
    }
}

// MARK: - Insert Type

enum InsertType {
    case text, photo, code, divider
}

// MARK: - Floating Insert Menu

struct FloatingInsertMenu: View {
    @Binding var isExpanded: Bool
    let yPosition: CGFloat
    let onInsert: (InsertType) -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Plus / Close button
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }) {
                HeroIcon(isExpanded ? .xMark : .plus, size: 16)
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        Circle()
                            .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            if isExpanded {
                HStack(spacing: 6) {
                    insertButton(icon: .pencil, type: .text, help: "Insert Text Block")
                    insertButton(icon: .photo, type: .photo, help: "Insert Photo")
                    insertButton(icon: .codeBracket, type: .code, help: "Insert Code")
                    insertButton(icon: .minus, type: .divider, help: "Insert Divider")
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .padding(.leading, 8)
        .offset(y: yPosition)
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
    }

    private func insertButton(icon: HeroIconName, type: InsertType, help: String) -> some View {
        Button(action: { onInsert(type) }) {
            HeroIcon(icon, size: 15)
                .foregroundColor(.secondary)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Live Markdown Editor (WYSIWYG)

struct LiveMarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    var theme: Theme
    @Binding var formattingAction: MarkdownFormatting?
    @Binding var cursorLineRect: CGRect
    @Binding var isOnEmptyLine: CGFloat?
    var isDark: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = LiveMarkdownNSTextView()

        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 40, height: 24)
        textView.backgroundColor = NSColor.textBackgroundColor
        textView.insertionPointColor = NSColor.controlAccentColor
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.smartInsertDeleteEnabled = false

        // Context menu for formatting
        textView.menu = createContextMenu(coordinator: context.coordinator)

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor

        context.coordinator.textView = textView
        context.coordinator.applyMarkdownStyling()

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? LiveMarkdownNSTextView else { return }

        // Sync appearance for dark mode
        let targetAppearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        if scrollView.appearance?.name != targetAppearance?.name {
            scrollView.appearance = targetAppearance
            textView.appearance = targetAppearance
            textView.backgroundColor = NSColor.textBackgroundColor
            scrollView.backgroundColor = NSColor.textBackgroundColor
            context.coordinator.applyMarkdownStyling()
        }

        if textView.string != text {
            let selectedRanges = textView.selectedRanges
            context.coordinator.isUpdating = true
            textView.string = text
            context.coordinator.applyMarkdownStyling()
            textView.selectedRanges = selectedRanges
            context.coordinator.isUpdating = false
        }

        // Handle formatting action
        if let action = formattingAction {
            context.coordinator.applyFormatting(action, to: textView)
            DispatchQueue.main.async {
                self.formattingAction = nil
            }
        }
    }

    private func createContextMenu(coordinator: Coordinator) -> NSMenu {
        let menu = NSMenu()

        let items: [(String, MarkdownFormatting?)] = [
            ("Bold", .bold),
            ("Italic", .italic),
            ("Strikethrough", .strikethrough),
            ("|", nil),
            ("Heading 1", .heading1),
            ("Heading 2", .heading2),
            ("Heading 3", .heading3),
            ("|", nil),
            ("Code (Inline)", .codeInline),
            ("Code Block", .codeBlock),
            ("|", nil),
            ("Bullet List", .bulletList),
            ("Numbered List", .numberedList),
            ("Task List", .taskList),
            ("|", nil),
            ("Link", .link),
            ("Image", .image),
            ("Blockquote", .blockquote),
            ("Horizontal Rule", .horizontalRule),
            ("Table", .table),
        ]

        for (title, formatting) in items {
            if title == "|" {
                menu.addItem(NSMenuItem.separator())
            } else {
                let item = NSMenuItem(title: title, action: #selector(Coordinator.menuFormatAction(_:)), keyEquivalent: "")
                item.target = coordinator
                item.representedObject = formatting
                menu.addItem(item)
            }
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: ""))

        return menu
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LiveMarkdownTextEditor
        weak var textView: LiveMarkdownNSTextView?
        var isUpdating = false

        init(_ parent: LiveMarkdownTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating, let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            applyMarkdownStyling()
            updateCursorPosition()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isUpdating else { return }
            applyMarkdownStyling()
            updateCursorPosition()
        }

        private func updateCursorPosition() {
            guard let textView = textView else {
                DispatchQueue.main.async { self.parent.isOnEmptyLine = nil }
                return
            }

            let selectedRange = textView.selectedRange()
            guard selectedRange.location != NSNotFound, selectedRange.length == 0 else {
                DispatchQueue.main.async { self.parent.isOnEmptyLine = nil }
                return
            }

            let text = textView.string as NSString
            guard selectedRange.location <= text.length else {
                DispatchQueue.main.async { self.parent.isOnEmptyLine = nil }
                return
            }
            let lineRange = text.lineRange(for: NSRange(location: selectedRange.location, length: 0))
            let lineContent = text.substring(with: lineRange).trimmingCharacters(in: .newlines)

            if lineContent.isEmpty {
                let glyphIndex = textView.layoutManager?.glyphIndexForCharacter(at: selectedRange.location) ?? 0
                var lineRect = textView.layoutManager?.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil) ?? .zero
                lineRect.origin.y += textView.textContainerInset.height
                // Convert to scroll view coordinates
                let scrollView = textView.enclosingScrollView
                let visibleRect = scrollView?.contentView.bounds ?? .zero
                let yInView = lineRect.origin.y - visibleRect.origin.y
                DispatchQueue.main.async {
                    self.parent.isOnEmptyLine = yInView
                    self.parent.cursorLineRect = lineRect
                }
            } else {
                DispatchQueue.main.async {
                    self.parent.isOnEmptyLine = nil
                }
            }
        }

        @objc func menuFormatAction(_ sender: NSMenuItem) {
            guard let formatting = sender.representedObject as? MarkdownFormatting,
                  let textView = textView else { return }
            applyFormatting(formatting, to: textView)
        }

        func applyFormatting(_ formatting: MarkdownFormatting, to textView: NSTextView) {
            let range = textView.selectedRange()
            let text = textView.string as NSString
            guard range.location != NSNotFound, range.upperBound <= text.length else { return }
            let selected = range.length > 0 ? text.substring(with: range) : ""

            let replacement: String
            var cursorOffset: Int = 0

            switch formatting {
            case .bold:
                replacement = "**\(selected)**"
                cursorOffset = selected.isEmpty ? 2 : replacement.count
            case .italic:
                replacement = "_\(selected)_"
                cursorOffset = selected.isEmpty ? 1 : replacement.count
            case .strikethrough:
                replacement = "~~\(selected)~~"
                cursorOffset = selected.isEmpty ? 2 : replacement.count
            case .heading1:
                replacement = "# \(selected)"
                cursorOffset = replacement.count
            case .heading2:
                replacement = "## \(selected)"
                cursorOffset = replacement.count
            case .heading3:
                replacement = "### \(selected)"
                cursorOffset = replacement.count
            case .codeInline:
                replacement = "`\(selected)`"
                cursorOffset = selected.isEmpty ? 1 : replacement.count
            case .codeBlock:
                replacement = "```\n\(selected)\n```"
                cursorOffset = selected.isEmpty ? 4 : replacement.count
            case .bulletList:
                replacement = "- \(selected)"
                cursorOffset = replacement.count
            case .numberedList:
                replacement = "1. \(selected)"
                cursorOffset = replacement.count
            case .taskList:
                replacement = "- [ ] \(selected)"
                cursorOffset = replacement.count
            case .link:
                replacement = "[\(selected.isEmpty ? "text" : selected)](url)"
                cursorOffset = selected.isEmpty ? 1 : replacement.count
            case .image:
                replacement = "![\(selected.isEmpty ? "alt" : selected)](url)"
                cursorOffset = selected.isEmpty ? 2 : replacement.count
            case .blockquote:
                replacement = "> \(selected)"
                cursorOffset = replacement.count
            case .horizontalRule:
                replacement = "\n---\n"
                cursorOffset = replacement.count
            case .table:
                replacement = "| Header 1 | Header 2 |\n| --- | --- |\n| Cell 1 | Cell 2 |"
                cursorOffset = replacement.count
            }

            textView.insertText(replacement, replacementRange: range)
            if selected.isEmpty {
                textView.setSelectedRange(NSRange(location: range.location + cursorOffset, length: 0))
            }
            parent.text = textView.string
            applyMarkdownStyling()
        }

        // MARK: - Markdown Styling

        func applyMarkdownStyling() {
            guard let textView = textView, let storage = textView.textStorage else { return }
            let text = textView.string
            let fullRange = NSRange(location: 0, length: (text as NSString).length)
            let theme = parent.theme

            let selectedRange = textView.selectedRange()
            let nsText = text as NSString
            let safeCursorLocation: Int
            if selectedRange.location == NSNotFound || selectedRange.location > nsText.length {
                safeCursorLocation = 0
            } else {
                safeCursorLocation = selectedRange.location
            }
            let cursorLineRange = nsText.lineRange(for: NSRange(location: safeCursorLocation, length: 0))

            let baseFont = NSFont(name: theme.previewFontName, size: theme.previewFontSize)
                ?? NSFont.systemFont(ofSize: theme.previewFontSize)

            storage.beginEditing()

            // Base style
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = theme.editorLineSpacing
            storage.setAttributes([
                .font: baseFont,
                .foregroundColor: NSColor.textColor,
                .paragraphStyle: paragraphStyle
            ], range: fullRange)

            let lines = text.components(separatedBy: "\n")
            var location = 0
            var inCodeBlock = false

            for line in lines {
                let lineRange = NSRange(location: location, length: (line as NSString).length)
                let isCursorLine = NSIntersectionRange(lineRange, cursorLineRange).length > 0 ||
                    (cursorLineRange.location >= lineRange.location &&
                     cursorLineRange.location <= lineRange.location + lineRange.length)

                // Code block fence detection
                if line.hasPrefix("```") {
                    inCodeBlock.toggle()
                    let monoFont = NSFont(name: theme.previewCodeFontName, size: theme.previewCodeFontSize)
                        ?? NSFont.monospacedSystemFont(ofSize: theme.previewCodeFontSize, weight: .regular)
                    storage.addAttributes([
                        .font: monoFont,
                        .foregroundColor: NSColor.tertiaryLabelColor,
                        .backgroundColor: NSColor.quaternaryLabelColor
                    ], range: lineRange)
                    location += (line as NSString).length + 1
                    continue
                }

                // Inside code block - mono font, no further styling
                if inCodeBlock {
                    let monoFont = NSFont(name: theme.previewCodeFontName, size: theme.previewCodeFontSize)
                        ?? NSFont.monospacedSystemFont(ofSize: theme.previewCodeFontSize, weight: .regular)
                    storage.addAttributes([
                        .font: monoFont,
                        .backgroundColor: NSColor.quaternaryLabelColor
                    ], range: lineRange)
                    location += (line as NSString).length + 1
                    continue
                }

                // Headings (H1-H6)
                let headingPatterns: [(String, CGFloat, NSFont.Weight)] = [
                    ("# ", 2.0, .bold),
                    ("## ", 1.5, .bold),
                    ("### ", 1.25, .semibold),
                    ("#### ", 1.1, .semibold),
                    ("##### ", 1.0, .semibold),
                    ("###### ", 0.9, .semibold),
                ]
                for (prefix, scale, weight) in headingPatterns {
                    if line.hasPrefix(prefix) && !line.hasPrefix(prefix + "#") {
                        let headingFont = NSFont.systemFont(ofSize: theme.previewFontSize * scale, weight: weight)
                        storage.addAttributes([
                            .font: headingFont,
                            .foregroundColor: NSColor.textColor
                        ], range: lineRange)
                        let prefixRange = NSRange(location: location, length: prefix.count)
                        if isCursorLine {
                            storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                        } else {
                            hideSyntax(storage: storage, range: prefixRange)
                        }
                        break
                    }
                }

                // Blockquote (including callouts like > [!NOTE])
                if line.hasPrefix("> ") {
                    let bqStyle = NSMutableParagraphStyle()
                    bqStyle.lineSpacing = theme.editorLineSpacing
                    bqStyle.headIndent = 20
                    bqStyle.firstLineHeadIndent = 20
                    storage.addAttributes([
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .backgroundColor: NSColor.gray.withAlphaComponent(0.12),
                        .paragraphStyle: bqStyle
                    ], range: lineRange)
                    let prefixRange = NSRange(location: location, length: 2)
                    if isCursorLine {
                        storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                    } else {
                        hideSyntax(storage: storage, range: prefixRange)
                    }

                    // Callout type coloring > [!NOTE], > [!WARNING], etc.
                    if let calloutMatch = line.range(of: #"^\> \[!(\w+)\]"#, options: .regularExpression) {
                        let calloutNSRange = NSRange(calloutMatch, in: line)
                        let absRange = NSRange(location: location + calloutNSRange.location, length: calloutNSRange.length)
                        storage.addAttribute(.foregroundColor, value: NSColor.systemPurple, range: absRange)
                    }
                }

                // Horizontal rule
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                    storage.addAttribute(.foregroundColor, value: NSColor.separatorColor, range: lineRange)
                }

                // Task list items - [ ] / - [x]
                if line.hasPrefix("- [ ] ") || line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                    let prefixRange = NSRange(location: location, length: 6)
                    if isCursorLine {
                        storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                    } else {
                        let dashRange = NSRange(location: location, length: 2)
                        hideSyntax(storage: storage, range: dashRange)
                        let checkRange = NSRange(location: location + 2, length: 4)
                        storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: checkRange)
                    }
                    if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                        let contentRange = NSRange(location: location + 6, length: max(0, (line as NSString).length - 6))
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: contentRange)
                        storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
                    }
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                    let prefixRange = NSRange(location: location, length: 2)
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                }

                // Numbered list
                if let match = line.range(of: #"^\d+\. "#, options: .regularExpression) {
                    let nsRange = NSRange(match, in: line)
                    let absRange = NSRange(location: location + nsRange.location, length: nsRange.length)
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: absRange)
                }

                // Tag: #tag (not heading - no space after #, must be preceded by space or start)
                if !line.hasPrefix("#") {
                    if let tagRegex = try? NSRegularExpression(pattern: #"(?<=\s|^)#[a-zA-Z\u{AC00}-\u{D7A3}][a-zA-Z0-9_/\u{AC00}-\u{D7A3}]*"#, options: []) {
                        let tagMatches = tagRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length))
                        for tagMatch in tagMatches {
                            let absRange = NSRange(location: location + tagMatch.range.location, length: tagMatch.range.length)
                            storage.addAttribute(.foregroundColor, value: NSColor.systemBlue, range: absRange)
                        }
                    }
                }

                location += (line as NSString).length + 1
            }

            // Inline patterns - hide syntax on non-cursor lines
            applyInlinePattern(storage: storage, text: text, pattern: #"\*\*\*(.+?)\*\*\*"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.bold.union(.italic)), size: theme.previewFontSize) ?? baseFont, syntaxLen: 3, cursorLineRange: cursorLineRange)
            applyInlinePattern(storage: storage, text: text, pattern: #"\*\*(.+?)\*\*"#, font: NSFont.boldSystemFont(ofSize: theme.previewFontSize), syntaxLen: 2, cursorLineRange: cursorLineRange)
            applyInlinePattern(storage: storage, text: text, pattern: #"(?<!\*)\*([^*]+?)\*(?!\*)"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.italic), size: theme.previewFontSize) ?? baseFont, syntaxLen: 1, cursorLineRange: cursorLineRange)
            applyInlinePattern(storage: storage, text: text, pattern: #"__(.+?)__"#, font: NSFont.boldSystemFont(ofSize: theme.previewFontSize), syntaxLen: 2, cursorLineRange: cursorLineRange)
            applyInlinePattern(storage: storage, text: text, pattern: #"(?<!_)_([^_]+?)_(?!_)"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.italic), size: theme.previewFontSize) ?? baseFont, syntaxLen: 1, cursorLineRange: cursorLineRange)

            // Strikethrough ~~text~~
            applyStrikethrough(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Highlight ==text==
            applyHighlight(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Inline code `text`
            applyInlineCode(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Comment %%text%%
            applyComment(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Wiki links [[link]] and [[link|alias]]
            applyWikiLinks(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Embeds ![[file]]
            applyEmbeds(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Standard links [text](url)
            applyLinks(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Footnotes [^1]
            applyFootnotes(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Math inline $...$
            applyInlineMath(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Math block $$...$$
            applyBlockMath(storage: storage, text: text, cursorLineRange: cursorLineRange)

            // Tables
            applyTableStyling(storage: storage, text: text, cursorLineRange: cursorLineRange)

            storage.endEditing()
        }

        private func hideSyntax(storage: NSTextStorage, range: NSRange) {
            storage.addAttribute(.foregroundColor, value: NSColor.clear, range: range)
            storage.addAttribute(.font, value: NSFont.systemFont(ofSize: 0.1), range: range)
        }

        private func isRangeOnCursorLine(_ range: NSRange, cursorLineRange: NSRange) -> Bool {
            return NSIntersectionRange(range, cursorLineRange).length > 0
        }

        private func applyInlinePattern(storage: NSTextStorage, text: String, pattern: String, font: NSFont, syntaxLen: Int, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                let fullRange = match.range
                storage.addAttribute(.font, value: font, range: fullRange)

                if syntaxLen > 0 {
                    let prefixRange = NSRange(location: fullRange.location, length: syntaxLen)
                    let suffixRange = NSRange(location: fullRange.location + fullRange.length - syntaxLen, length: syntaxLen)

                    if isRangeOnCursorLine(fullRange, cursorLineRange: cursorLineRange) {
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                    } else {
                        hideSyntax(storage: storage, range: prefixRange)
                        hideSyntax(storage: storage, range: suffixRange)
                    }
                }
            }
        }

        private func applyStrikethrough(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"~~(.+?)~~"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: match.range)
                let prefixRange = NSRange(location: match.range.location, length: 2)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 2, length: 2)
                if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                } else {
                    hideSyntax(storage: storage, range: prefixRange)
                    hideSyntax(storage: storage, range: suffixRange)
                }
            }
        }

        private func applyHighlight(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"==(.+?)=="#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                storage.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.3), range: match.range)
                let prefixRange = NSRange(location: match.range.location, length: 2)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 2, length: 2)
                if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                } else {
                    hideSyntax(storage: storage, range: prefixRange)
                    hideSyntax(storage: storage, range: suffixRange)
                }
            }
        }

        private func applyComment(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"%%(.+?)%%"#, options: [.dotMatchesLineSeparators]) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: match.range)
                } else {
                    storage.addAttribute(.foregroundColor, value: NSColor.clear, range: match.range)
                    storage.addAttribute(.font, value: NSFont.systemFont(ofSize: 0.1), range: match.range)
                }
            }
        }

        private func applyWikiLinks(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                let fullRange = match.range
                if match.numberOfRanges >= 3 && match.range(at: 2).location != NSNotFound {
                    let aliasRange = match.range(at: 2)
                    storage.addAttributes([
                        .foregroundColor: NSColor.systemPurple,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: aliasRange)
                } else {
                    let linkRange = match.range(at: 1)
                    storage.addAttributes([
                        .foregroundColor: NSColor.systemPurple,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: linkRange)
                }

                let openBrackets = NSRange(location: fullRange.location, length: 2)
                let closeBrackets = NSRange(location: fullRange.location + fullRange.length - 2, length: 2)
                if isRangeOnCursorLine(fullRange, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: openBrackets)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: closeBrackets)
                    if match.numberOfRanges >= 3 && match.range(at: 2).location != NSNotFound {
                        let linkRange = match.range(at: 1)
                        let pipeRange = NSRange(location: linkRange.location + linkRange.length, length: 1)
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: pipeRange)
                    }
                } else {
                    hideSyntax(storage: storage, range: openBrackets)
                    hideSyntax(storage: storage, range: closeBrackets)
                    if match.numberOfRanges >= 3 && match.range(at: 2).location != NSNotFound {
                        let linkRange = match.range(at: 1)
                        let linkAndPipe = NSRange(location: linkRange.location, length: linkRange.length + 1)
                        hideSyntax(storage: storage, range: linkAndPipe)
                    }
                }
            }
        }

        private func applyEmbeds(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"!\[\[([^\]]+)\]\]"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                let fullRange = match.range
                storage.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: fullRange)

                let prefixRange = NSRange(location: fullRange.location, length: 3)
                let suffixRange = NSRange(location: fullRange.location + fullRange.length - 2, length: 2)
                if isRangeOnCursorLine(fullRange, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                } else {
                    hideSyntax(storage: storage, range: prefixRange)
                    hideSyntax(storage: storage, range: suffixRange)
                }
            }
        }

        private func applyInlineCode(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"(?<!`)`([^`]+)`(?!`)"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                let monoFont = NSFont(name: parent.theme.previewCodeFontName, size: parent.theme.previewCodeFontSize)
                    ?? NSFont.monospacedSystemFont(ofSize: parent.theme.previewCodeFontSize, weight: .regular)
                storage.addAttributes([
                    .font: monoFont,
                    .backgroundColor: NSColor.quaternaryLabelColor
                ], range: match.range)
                let prefixRange = NSRange(location: match.range.location, length: 1)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 1, length: 1)
                if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                } else {
                    hideSyntax(storage: storage, range: prefixRange)
                    hideSyntax(storage: storage, range: suffixRange)
                }
            }
        }

        private func applyLinks(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                if match.numberOfRanges >= 3 {
                    let textRange = match.range(at: 1)
                    let urlRange = match.range(at: 2)
                    guard urlRange.location != NSNotFound, urlRange.upperBound <= nsText.length else { continue }
                    let urlString = nsText.substring(with: urlRange)

                    storage.addAttributes([
                        .foregroundColor: NSColor.controlAccentColor,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: textRange)

                    if let url = URL(string: urlString) {
                        storage.addAttribute(.link, value: url, range: textRange)
                    }

                    let openBracket = NSRange(location: match.range.location, length: 1)
                    let closeBracketAndUrl = NSRange(
                        location: textRange.location + textRange.length,
                        length: match.range.length - textRange.length - 1
                    )
                    if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: openBracket)
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: closeBracketAndUrl)
                    } else {
                        hideSyntax(storage: storage, range: openBracket)
                        hideSyntax(storage: storage, range: closeBracketAndUrl)
                    }
                }
            }
        }

        private func applyFootnotes(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"\[\^([^\]]+)\]"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                storage.addAttributes([
                    .foregroundColor: NSColor.systemOrange,
                    .font: NSFont.systemFont(ofSize: parent.theme.previewFontSize * 0.8)
                ], range: match.range)
                storage.addAttribute(.baselineOffset, value: 4, range: match.range)
            }
        }

        private func applyInlineMath(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"(?<!\$)\$([^$\n]+)\$(?!\$)"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            let mathFont = NSFont(name: "Menlo", size: parent.theme.previewFontSize)
                ?? NSFont.monospacedSystemFont(ofSize: parent.theme.previewFontSize, weight: .regular)

            for match in matches {
                storage.addAttributes([
                    .font: mathFont,
                    .foregroundColor: NSColor.systemGreen
                ], range: match.range)
                let prefixRange = NSRange(location: match.range.location, length: 1)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 1, length: 1)
                if isRangeOnCursorLine(match.range, cursorLineRange: cursorLineRange) {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                } else {
                    hideSyntax(storage: storage, range: prefixRange)
                    hideSyntax(storage: storage, range: suffixRange)
                }
            }
        }

        private func applyBlockMath(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            guard let regex = try? NSRegularExpression(pattern: #"\$\$\n([\s\S]*?)\n\$\$"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            let mathFont = NSFont(name: "Menlo", size: parent.theme.previewFontSize)
                ?? NSFont.monospacedSystemFont(ofSize: parent.theme.previewFontSize, weight: .regular)

            for match in matches {
                storage.addAttributes([
                    .font: mathFont,
                    .foregroundColor: NSColor.systemGreen,
                    .backgroundColor: NSColor.quaternaryLabelColor
                ], range: match.range)
            }
        }

        private func applyTableStyling(storage: NSTextStorage, text: String, cursorLineRange: NSRange) {
            let lines = text.components(separatedBy: "\n")
            var location = 0
            let monoFont = NSFont(name: parent.theme.previewCodeFontName, size: parent.theme.previewFontSize - 1)
                ?? NSFont.monospacedSystemFont(ofSize: parent.theme.previewFontSize - 1, weight: .regular)

            var i = 0
            while i < lines.count {
                let line = lines[i]
                let lineRange = NSRange(location: location, length: (line as NSString).length)

                // Detect table: line starts and ends with | or next line is separator
                if line.hasPrefix("|") && line.hasSuffix("|") {
                    // Check if this is part of a table block
                    let isHeaderSeparator = line.range(of: #"^\|[\s\-:|]+\|$"#, options: .regularExpression) != nil
                    let nextLineIsSeparator = (i + 1 < lines.count) &&
                        lines[i + 1].range(of: #"^\|[\s\-:|]+\|$"#, options: .regularExpression) != nil
                    let prevLineIsTable = (i > 0) && lines[i - 1].hasPrefix("|") && lines[i - 1].hasSuffix("|")

                    if isHeaderSeparator || nextLineIsSeparator || prevLineIsTable {
                        // Apply monospace font for alignment
                        storage.addAttributes([
                            .font: monoFont,
                            .backgroundColor: NSColor.quaternaryLabelColor.withAlphaComponent(0.3)
                        ], range: lineRange)

                        // Style separator line (|---|---|)
                        if isHeaderSeparator {
                            storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: lineRange)
                        }

                        // Style pipe characters
                        let nsLine = line as NSString
                        let pipeValue = UInt16(124) // "|"
                        for charIdx in 0..<nsLine.length {
                            if nsLine.character(at: charIdx) == pipeValue {
                                let pipeRange = NSRange(location: location + charIdx, length: 1)
                                storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor.withAlphaComponent(0.6), range: pipeRange)
                            }
                        }

                        // Bold the header row (first row before separator)
                        if nextLineIsSeparator {
                            let boldFont = NSFont.monospacedSystemFont(ofSize: parent.theme.previewFontSize - 1, weight: .bold)
                            storage.addAttribute(.font, value: boldFont, range: lineRange)
                        }
                    }
                }

                location += (line as NSString).length + 1
                i += 1
            }
        }
    }
}

class LiveMarkdownNSTextView: NSTextView {
    override func menu(for event: NSEvent) -> NSMenu? {
        return self.menu
    }
}

// MARK: - Markdown Rendered Preview (Read-only)

struct MarkdownRenderedPreview: NSViewRepresentable {
    var text: String
    var theme: Theme
    var zoomLevel: CGFloat
    var baseURL: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.pageZoom = zoomLevel
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if webView.pageZoom != zoomLevel {
            webView.pageZoom = zoomLevel
        }

        let isDark = theme.appearance == .dark || (theme.appearance == .system && NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let textSnapshot = text
        let baseURLSnapshot = baseURL
        let basePath = baseURL?.path
        let coordinator = context.coordinator

        coordinator.renderWorkItem?.cancel()
        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem {
            let html = generateHTML(from: textSnapshot, isDark: isDark)
            DispatchQueue.main.async { [weak webView] in
                guard !workItem.isCancelled, let webView else { return }
                guard html != coordinator.lastHTML || basePath != coordinator.lastBasePath else { return }
                coordinator.lastHTML = html
                coordinator.lastBasePath = basePath
                webView.loadHTMLString(html, baseURL: baseURLSnapshot)
            }
        }

        coordinator.renderWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.18, execute: workItem)
    }

    class Coordinator {
        var lastHTML = ""
        var lastBasePath: String?
        var renderWorkItem: DispatchWorkItem?

        deinit {
            renderWorkItem?.cancel()
        }
    }

    private func generateHTML(from markdown: String, isDark: Bool) -> String {
        let textColor = isDark ? "#e0e0e0" : "#1d1d1f"
        let bgColor = isDark ? "#1e1e1e" : "#ffffff"
        let codeBackground = isDark ? "#2d2d2d" : "#f5f5f5"
        let blockquoteBorder = isDark ? "#555555" : "#d0d0d0"
        let linkColor = isDark ? "#64b5f6" : "#0066cc"

        let rendered = markdownToHTML(markdown)

        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <style>
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body {
                font-family: \(theme.previewFontName), -apple-system, sans-serif;
                font-size: \(theme.previewFontSize)px;
                line-height: 1.7;
                color: \(textColor);
                background: \(bgColor);
                padding: 24px 40px;
                max-width: \(Int(theme.previewMaxWidth))px;
                margin: 0 auto;
            }
            h1 { font-size: 2em; font-weight: 700; margin: 0.8em 0 0.4em; }
            h2 { font-size: 1.5em; font-weight: 700; margin: 0.8em 0 0.4em; }
            h3 { font-size: 1.25em; font-weight: 600; margin: 0.8em 0 0.4em; }
            h4 { font-size: 1.1em; font-weight: 600; margin: 0.8em 0 0.4em; }
            p { margin: 0.5em 0; }
            ul, ol { padding-left: 1.5em; margin: 0.5em 0; }
            li { margin: 0.2em 0; }
            code {
                font-family: \(theme.previewCodeFontName), ui-monospace, monospace;
                font-size: \(theme.previewCodeFontSize)px;
                background: \(codeBackground);
                padding: 0.15em 0.4em;
                border-radius: 4px;
            }
            pre {
                background: \(codeBackground);
                padding: 12px 16px;
                border-radius: 8px;
                overflow-x: auto;
                margin: 0.8em 0;
            }
            pre code { background: none; padding: 0; font-size: \(theme.previewCodeFontSize)px; }
            blockquote {
                border-left: 3px solid \(blockquoteBorder);
                padding: 0.5em 16px;
                color: \(isDark ? "#aaaaaa" : "#666666");
                margin: 0.5em 0;
                background: \(codeBackground);
                border-radius: 4px;
            }
            hr { border: none; border-top: 1px solid \(blockquoteBorder); margin: 1.5em 0; }
            a { color: \(linkColor); text-decoration: none; }
            a:hover { text-decoration: underline; }
            strong { font-weight: 700; }
            em { font-style: italic; }
            del { text-decoration: line-through; }
            img { max-width: 100%; border-radius: 6px; }
            table { border-collapse: collapse; margin: 0.8em 0; width: 100%; }
            th, td { border: 1px solid \(blockquoteBorder); padding: 8px 12px; text-align: left; }
            th { font-weight: 600; background: \(codeBackground); }
            .task-list-item { list-style: none; margin-left: -1.5em; }
            .task-list-item input { margin-right: 0.5em; }
        </style>
        </head>
        <body>\(rendered)</body>
        </html>
        """
    }

    private func markdownToHTML(_ text: String) -> String {
        var html = ""
        let lines = text.components(separatedBy: "\n")
        var i = 0
        var inCodeBlock = false
        var codeBlockContent = ""
        var inList = false
        var listType = "" // "ul" or "ol"

        while i < lines.count {
            let line = lines[i]

            // Code blocks
            if line.hasPrefix("```") {
                if inCodeBlock {
                    html += "<pre><code>\(escapeHTML(codeBlockContent))</code></pre>\n"
                    codeBlockContent = ""
                    inCodeBlock = false
                } else {
                    if inList { html += "</\(listType)>\n"; inList = false }
                    inCodeBlock = true
                }
                i += 1
                continue
            }

            if inCodeBlock {
                codeBlockContent += (codeBlockContent.isEmpty ? "" : "\n") + line
                i += 1
                continue
            }

            // Blank line
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if inList { html += "</\(listType)>\n"; inList = false }
                i += 1
                continue
            }

            // Headings
            if line.hasPrefix("#### ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h4>\(processInline(String(line.dropFirst(5))))</h4>\n"
                i += 1; continue
            }
            if line.hasPrefix("### ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h3>\(processInline(String(line.dropFirst(4))))</h3>\n"
                i += 1; continue
            }
            if line.hasPrefix("## ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h2>\(processInline(String(line.dropFirst(3))))</h2>\n"
                i += 1; continue
            }
            if line.hasPrefix("# ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h1>\(processInline(String(line.dropFirst(2))))</h1>\n"
                i += 1; continue
            }

            // Horizontal rule
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<hr>\n"
                i += 1; continue
            }

            // Task list
            if line.hasPrefix("- [ ] ") || line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                if !inList || listType != "ul" {
                    if inList { html += "</\(listType)>\n" }
                    html += "<ul>\n"; inList = true; listType = "ul"
                }
                let checked = line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ")
                let content = String(line.dropFirst(6))
                html += "<li class=\"task-list-item\"><input type=\"checkbox\" disabled \(checked ? "checked" : "")>\(processInline(content))</li>\n"
                i += 1; continue
            }

            // Unordered list
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                if !inList || listType != "ul" {
                    if inList { html += "</\(listType)>\n" }
                    html += "<ul>\n"; inList = true; listType = "ul"
                }
                let content = String(line.dropFirst(2))
                html += "<li>\(processInline(content))</li>\n"
                i += 1; continue
            }

            // Indented list items (sub-items with spaces/tabs)
            if (line.hasPrefix("    - ") || line.hasPrefix("\t- ")) && inList {
                let content = line.trimmingCharacters(in: .whitespaces)
                if content.hasPrefix("- ") {
                    html += "<li style=\"margin-left:1.5em\">\(processInline(String(content.dropFirst(2))))</li>\n"
                }
                i += 1; continue
            }

            // Ordered list
            if let _ = line.range(of: #"^\d+\. "#, options: .regularExpression) {
                if !inList || listType != "ol" {
                    if inList { html += "</\(listType)>\n" }
                    html += "<ol>\n"; inList = true; listType = "ol"
                }
                let content = line.replacingOccurrences(of: #"^\d+\. "#, with: "", options: .regularExpression)
                html += "<li>\(processInline(content))</li>\n"
                i += 1; continue
            }

            // Blockquote
            if line.hasPrefix("> ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<blockquote><p>\(processInline(String(line.dropFirst(2))))</p></blockquote>\n"
                i += 1; continue
            }

            // Table
            if line.contains("|") && i + 1 < lines.count && lines[i + 1].contains("---") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += renderTable(lines: lines, startIndex: &i)
                continue
            }

            // Paragraph
            if inList { html += "</\(listType)>\n"; inList = false }
            html += "<p>\(processInline(line))</p>\n"
            i += 1
        }

        if inList { html += "</\(listType)>\n" }
        if inCodeBlock { html += "<pre><code>\(escapeHTML(codeBlockContent))</code></pre>\n" }

        return html
    }

    private func processInline(_ text: String) -> String {
        InlineMarkdown.render(text)
    }

    private func renderTable(lines: [String], startIndex i: inout Int) -> String {
        var html = "<table>\n<thead><tr>\n"

        // Header row
        let headers = lines[i].split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for header in headers {
            html += "<th>\(processInline(header))</th>\n"
        }
        html += "</tr></thead>\n<tbody>\n"

        i += 2 // skip header and separator

        while i < lines.count && lines[i].contains("|") {
            let cells = lines[i].split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            html += "<tr>\n"
            for cell in cells {
                html += "<td>\(processInline(cell))</td>\n"
            }
            html += "</tr>\n"
            i += 1
        }

        html += "</tbody></table>\n"
        return html
    }

    private func escapeHTML(_ text: String) -> String {
        InlineMarkdown.escapeHTML(text)
    }
}

// MARK: - Raw Code Editor

struct RawCodeEditor: NSViewRepresentable {
    @Binding var text: String
    var theme: Theme
    @Binding var formattingAction: MarkdownFormatting?
    @Binding var focusRequest: EditorFocusRequest?
    var zoomLevel: CGFloat
    var isDark: Bool
    var focusMode: Bool
    var isFindPresented: Bool
    var findQuery: String
    var replaceText: String
    var isFindCaseSensitive: Bool
    var findActionRequest: FindReplaceActionRequest?
    var onFindResult: (Int, Int) -> Void

    private var styleSignature: RawCodeStyleSignature {
        RawCodeStyleSignature(
            editorFontName: theme.editorFontName,
            editorFontSize: theme.editorFontSize,
            editorLineSpacing: theme.editorLineSpacing,
            zoomLevel: zoomLevel,
            isDark: isDark,
            focusMode: focusMode
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = NSTextView()

        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = editorFont()
        textView.textColor = NSColor.textColor
        textView.backgroundColor = NSColor.textBackgroundColor
        textView.isEditable = true
        textView.isSelectable = true
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 40, height: 24)
        textView.insertionPointColor = NSColor.controlAccentColor
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.defaultParagraphStyle = paragraphStyle()

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor

        context.coordinator.textView = textView
        context.coordinator.lastStyleSignature = styleSignature
        context.coordinator.applyTextStyling(to: textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.parent = self

        let targetAppearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        var needsTextStyling = context.coordinator.lastStyleSignature != styleSignature
        if scrollView.appearance?.name != targetAppearance?.name {
            scrollView.appearance = targetAppearance
            textView.appearance = targetAppearance
            textView.backgroundColor = NSColor.textBackgroundColor
            scrollView.backgroundColor = NSColor.textBackgroundColor
            textView.textColor = NSColor.textColor
            needsTextStyling = true
        }

        if textView.string != text {
            let ranges = textView.selectedRanges
            textView.string = text
            textView.selectedRanges = ranges
            needsTextStyling = true
        }

        let font = editorFont()
        if textView.font?.fontName != font.fontName || textView.font?.pointSize != font.pointSize {
            textView.font = font
            needsTextStyling = true
        }

        context.coordinator.lastStyleSignature = styleSignature
        if needsTextStyling {
            context.coordinator.applyTextStyling(to: textView)
        } else {
            context.coordinator.refreshTypingAttributes(in: textView)
        }

        if let action = formattingAction {
            context.coordinator.applyFormatting(action, to: textView)
            DispatchQueue.main.async { self.formattingAction = nil }
        }

        if let request = focusRequest,
           request.fileURL == AppState.shared.selectedFile?.url {
            context.coordinator.focus(on: request, in: textView)
            DispatchQueue.main.async {
                self.focusRequest = nil
            }
        }

        context.coordinator.syncFindState(in: textView)
    }

    private func editorFont() -> NSFont {
        let fontSize = theme.editorFontSize * zoomLevel
        return NSFont(name: theme.editorFontName, size: fontSize)
        ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    private func paragraphStyle() -> NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = theme.editorLineSpacing
        return paragraphStyle
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RawCodeEditor
        weak var textView: NSTextView?
        private var matchRanges: [NSRange] = []
        private var currentMatchIndex = -1
        private var lastFindQuery = ""
        private var lastFindCaseSensitive = false
        private var lastFindPresented = false
        private var lastSearchedText = ""
        private var lastHandledFindActionID: UUID?
        fileprivate var lastStyleSignature: RawCodeStyleSignature?

        init(_ parent: RawCodeEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
            applyTextStyling(to: tv)
            if parent.isFindPresented {
                syncFindState(in: tv, forceRefresh: true)
            }
        }

        func focus(on request: EditorFocusRequest, in textView: NSTextView) {
            let maxLength = (textView.string as NSString).length
            guard maxLength > 0 else { return }

            let safeLocation = min(request.selectedRange.location, maxLength - 1)
            let safeLength = min(request.selectedRange.length, maxLength - safeLocation)
            let safeRange = NSRange(location: safeLocation, length: safeLength)

            textView.window?.makeFirstResponder(textView)
            textView.setSelectedRange(safeRange)
            textView.scrollRangeToVisible(safeRange)
            if parent.focusMode || !matchRanges.isEmpty {
                applyTextStyling(to: textView)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            guard parent.focusMode || !matchRanges.isEmpty else { return }
            applyTextStyling(to: tv)
        }

        func syncFindState(in textView: NSTextView, forceRefresh: Bool = false) {
            guard parent.isFindPresented else {
                if lastFindPresented || !matchRanges.isEmpty {
                    matchRanges = []
                    currentMatchIndex = -1
                    applyTextStyling(to: textView)
                    parent.onFindResult(0, 0)
                }
                lastFindPresented = false
                lastFindQuery = parent.findQuery
                lastFindCaseSensitive = parent.isFindCaseSensitive
                return
            }

            let textChanged = lastSearchedText != textView.string
            let shouldRefresh = forceRefresh ||
                textChanged ||
                lastFindPresented != parent.isFindPresented ||
                lastFindQuery != parent.findQuery ||
                lastFindCaseSensitive != parent.isFindCaseSensitive

            if shouldRefresh {
                refreshMatches(in: textView)
                lastFindPresented = parent.isFindPresented
                lastFindQuery = parent.findQuery
                lastFindCaseSensitive = parent.isFindCaseSensitive
                lastSearchedText = textView.string
            }

            guard let request = parent.findActionRequest,
                  request.id != lastHandledFindActionID,
                  parent.isFindPresented else { return }

            switch request.action {
            case .findNext:
                moveToMatch(step: 1, in: textView)
            case .findPrevious:
                moveToMatch(step: -1, in: textView)
            case .replaceCurrent:
                replaceCurrentMatch(in: textView)
            case .replaceAll:
                replaceAllMatches(in: textView)
            }

            lastHandledFindActionID = request.id
            lastSearchedText = textView.string
        }

        private func refreshMatches(in textView: NSTextView) {
            guard parent.isFindPresented, !parent.findQuery.isEmpty else {
                matchRanges = []
                currentMatchIndex = -1
                parent.onFindResult(0, 0)
                return
            }

            matchRanges = findMatches(in: textView.string, query: parent.findQuery, caseSensitive: parent.isFindCaseSensitive)
            currentMatchIndex = matchRanges.isEmpty ? -1 : 0
            applyTextStyling(to: textView)
            if currentMatchIndex >= 0 {
                revealCurrentMatch(in: textView, focusEditor: false)
            } else {
                parent.onFindResult(0, 0)
            }
        }

        private func findMatches(in text: String, query: String, caseSensitive: Bool) -> [NSRange] {
            guard !query.isEmpty else { return [] }

            let nsText = text as NSString
            let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
            var ranges: [NSRange] = []
            var searchRange = NSRange(location: 0, length: nsText.length)

            while searchRange.location < nsText.length {
                let foundRange = nsText.range(of: query, options: options, range: searchRange)
                if foundRange.location == NSNotFound {
                    break
                }
                ranges.append(foundRange)
                let nextLocation = foundRange.location + max(foundRange.length, 1)
                if nextLocation >= nsText.length {
                    break
                }
                searchRange = NSRange(location: nextLocation, length: nsText.length - nextLocation)
            }

            return ranges
        }

        private func moveToMatch(step: Int, in textView: NSTextView) {
            guard !matchRanges.isEmpty else {
                parent.onFindResult(0, 0)
                return
            }

            currentMatchIndex = (currentMatchIndex + step + matchRanges.count) % matchRanges.count
            applyTextStyling(to: textView)
            revealCurrentMatch(in: textView, focusEditor: true)
        }

        private func revealCurrentMatch(in textView: NSTextView, focusEditor: Bool) {
            guard currentMatchIndex >= 0, currentMatchIndex < matchRanges.count else { return }
            let range = matchRanges[currentMatchIndex]
            if focusEditor {
                textView.window?.makeFirstResponder(textView)
                textView.setSelectedRange(range)
                textView.showFindIndicator(for: range)
            }
            textView.scrollRangeToVisible(range)
            parent.onFindResult(matchRanges.count, currentMatchIndex + 1)
        }

        private func replaceCurrentMatch(in textView: NSTextView) {
            guard currentMatchIndex >= 0, currentMatchIndex < matchRanges.count else { return }
            let range = matchRanges[currentMatchIndex]
            textView.insertText(parent.replaceText, replacementRange: range)
            parent.text = textView.string
            refreshMatches(in: textView)
        }

        private func replaceAllMatches(in textView: NSTextView) {
            guard !matchRanges.isEmpty, let textStorage = textView.textStorage else { return }

            textStorage.beginEditing()
            for range in matchRanges.reversed() {
                textStorage.replaceCharacters(in: range, with: parent.replaceText)
            }
            textStorage.endEditing()
            textView.didChangeText()
            parent.text = textView.string
            refreshMatches(in: textView)
        }

        func applyTextStyling(to textView: NSTextView? = nil) {
            guard let textView = textView ?? self.textView else { return }

            let fontSize = parent.theme.editorFontSize * parent.zoomLevel
            let font = NSFont(name: parent.theme.editorFontName, size: fontSize)
                ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = parent.theme.editorLineSpacing

            let activeAttributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: paragraphStyle,
                .foregroundColor: NSColor.textColor
            ]
            let dimmedAttributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: paragraphStyle,
                .foregroundColor: NSColor.textColor.withAlphaComponent(0.3)
            ]

            textView.defaultParagraphStyle = paragraphStyle
            textView.typingAttributes = activeAttributes

            guard let storage = textView.textStorage else { return }
            let nsText = textView.string as NSString
            let fullRange = NSRange(location: 0, length: nsText.length)

            if let layoutManager = textView.layoutManager {
                layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
            }

            storage.beginEditing()
            if nsText.length > 0 {
                storage.setAttributes(parent.focusMode ? dimmedAttributes : activeAttributes, range: fullRange)

                if parent.focusMode {
                    var location = min(textView.selectedRange().location, nsText.length)
                    if location == nsText.length && location > 0 {
                        location -= 1
                    }
                    let paragraphRange = nsText.paragraphRange(for: NSRange(location: location, length: 0))
                    storage.addAttributes(activeAttributes, range: paragraphRange)
                }
            }
            storage.endEditing()

            guard let layoutManager = textView.layoutManager, !matchRanges.isEmpty else { return }
            for (index, range) in matchRanges.enumerated() {
                let color = index == currentMatchIndex
                    ? NSColor.controlAccentColor.withAlphaComponent(0.35)
                    : NSColor.systemYellow.withAlphaComponent(0.3)
                layoutManager.addTemporaryAttributes([.backgroundColor: color], forCharacterRange: range)
            }
        }

        func refreshTypingAttributes(in textView: NSTextView) {
            let fontSize = parent.theme.editorFontSize * parent.zoomLevel
            let font = NSFont(name: parent.theme.editorFontName, size: fontSize)
                ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = parent.theme.editorLineSpacing
            textView.defaultParagraphStyle = paragraphStyle
            textView.typingAttributes = [
                .font: font,
                .paragraphStyle: paragraphStyle,
                .foregroundColor: NSColor.textColor
            ]
        }

        func applyFormatting(_ formatting: MarkdownFormatting, to textView: NSTextView) {
            let range = textView.selectedRange()
            let nsText = textView.string as NSString
            guard range.location != NSNotFound, range.upperBound <= nsText.length else { return }
            let selected = range.length > 0 ? nsText.substring(with: range) : ""

            let replacement: String
            var offset = 0

            switch formatting {
            case .bold: replacement = "**\(selected)**"; offset = selected.isEmpty ? 2 : replacement.count
            case .italic: replacement = "_\(selected)_"; offset = selected.isEmpty ? 1 : replacement.count
            case .strikethrough: replacement = "~~\(selected)~~"; offset = selected.isEmpty ? 2 : replacement.count
            case .heading1: replacement = "# \(selected)"; offset = replacement.count
            case .heading2: replacement = "## \(selected)"; offset = replacement.count
            case .heading3: replacement = "### \(selected)"; offset = replacement.count
            case .codeInline: replacement = "`\(selected)`"; offset = selected.isEmpty ? 1 : replacement.count
            case .codeBlock: replacement = "```\n\(selected)\n```"; offset = selected.isEmpty ? 4 : replacement.count
            case .bulletList: replacement = "- \(selected)"; offset = replacement.count
            case .numberedList: replacement = "1. \(selected)"; offset = replacement.count
            case .taskList: replacement = "- [ ] \(selected)"; offset = replacement.count
            case .link: replacement = "[\(selected.isEmpty ? "text" : selected)](url)"; offset = selected.isEmpty ? 1 : replacement.count
            case .image: replacement = "![\(selected.isEmpty ? "alt" : selected)](url)"; offset = selected.isEmpty ? 2 : replacement.count
            case .blockquote: replacement = "> \(selected)"; offset = replacement.count
            case .horizontalRule: replacement = "\n---\n"; offset = replacement.count
            case .table: replacement = "| Header 1 | Header 2 |\n| --- | --- |\n| Cell 1 | Cell 2 |"; offset = replacement.count
            }

            textView.insertText(replacement, replacementRange: range)
            if selected.isEmpty {
                textView.setSelectedRange(NSRange(location: range.location + offset, length: 0))
            }
            parent.text = textView.string
            applyTextStyling(to: textView)
            syncFindState(in: textView, forceRefresh: true)
        }
    }
}

fileprivate struct RawCodeStyleSignature: Equatable {
    let editorFontName: String
    let editorFontSize: CGFloat
    let editorLineSpacing: CGFloat
    let zoomLevel: CGFloat
    let isDark: Bool
    let focusMode: Bool
}
