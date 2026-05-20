import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

enum EditorMode: Int, CaseIterable {
    case edit = 0
    case preview = 1
    case code = 2

    var icon: String {
        switch self {
        case .edit: return "pencil"
        case .preview: return "eye"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    var label: String {
        switch self {
        case .edit: return "Edit"
        case .preview: return "Preview"
        case .code: return "Code"
        }
    }
}

struct LiveEditorView: View {
    @EnvironmentObject var appState: AppState
    @State private var editorMode: EditorMode = .edit
    @State private var floatingMenuPosition: CGFloat? = nil
    @State private var isFloatingMenuExpanded = false
    @State private var cursorLineRect: CGRect = .zero

    var body: some View {
        VStack(spacing: 0) {
            // File title bar
            HStack {
                if let file = appState.selectedFile {
                    Image(systemName: file.icon)
                        .foregroundColor(.secondary)
                    Text(file.name)
                        .font(.system(size: 12, weight: .medium))
                    if appState.isEdited {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6, height: 6)
                    }
                } else {
                    Text("No file selected")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()

                Text("\(appState.currentContent.split(separator: " ").count) words")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                // Dark/Light toggle
                Toggle(isOn: Binding(
                    get: { appState.preferredColorScheme == .dark },
                    set: { isDark in
                        appState.preferredColorScheme = isDark ? .dark : .light
                        appState.theme.appearance = isDark ? .dark : .light
                    }
                )) {
                    Image(systemName: appState.preferredColorScheme == .dark ? "moon.fill" : "sun.max.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help(appState.preferredColorScheme == .dark ? "Switch to Light" : "Switch to Dark")

                // Editor mode picker
                Picker("", selection: $editorMode) {
                    ForEach(EditorMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 180)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Editor content
            if appState.selectedFile != nil && !(appState.selectedFile!.isDirectory) {
                ZStack(alignment: .topLeading) {
                    switch editorMode {
                    case .edit:
                        LiveMarkdownTextEditor(
                            text: $appState.currentContent,
                            theme: appState.theme,
                            formattingAction: $appState.formattingAction,
                            cursorLineRect: $cursorLineRect,
                            isOnEmptyLine: $floatingMenuPosition
                        )
                    case .preview:
                        MarkdownRenderedPreview(
                            text: appState.currentContent,
                            theme: appState.theme
                        )
                    case .code:
                        RawCodeEditor(
                            text: $appState.currentContent,
                            theme: appState.theme,
                            formattingAction: $appState.formattingAction
                        )
                    }

                    // Floating insertion menu
                    if editorMode == .edit, let yPos = floatingMenuPosition {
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
                .scaleEffect(appState.zoomLevel, anchor: .topLeading)
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "pencil.and.outline")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("Select a file to start editing")
                        .font(.title3)
                        .foregroundColor(.secondary)
                    Text("⌘N to create a new file")
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
            }
        }
        .onChange(of: floatingMenuPosition) { _ in
            isFloatingMenuExpanded = false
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
        if panel.runModal() == .OK, let url = panel.url {
            let markdown = "\n![image](\(url.path))\n"
            appState.currentContent.append(markdown)
        }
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
                Image(systemName: isExpanded ? "xmark" : "plus")
                    .font(.system(size: 14, weight: .light))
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
                    insertButton(icon: "text.cursor", type: .text, help: "Insert Text Block")
                    insertButton(icon: "camera", type: .photo, help: "Insert Photo")
                    insertButton(icon: "chevron.left.forwardslash.chevron.right", type: .code, help: "Insert Code")
                    insertButton(icon: "minus", type: .divider, help: "Insert Divider")
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .padding(.leading, 8)
        .offset(y: yPosition)
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
    }

    private func insertButton(icon: String, type: InsertType, help: String) -> some View {
        Button(action: { onInsert(type) }) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .light))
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
            updateCursorPosition()
        }

        private func updateCursorPosition() {
            guard let textView = textView else {
                DispatchQueue.main.async { self.parent.isOnEmptyLine = nil }
                return
            }

            let selectedRange = textView.selectedRange()
            guard selectedRange.length == 0 else {
                DispatchQueue.main.async { self.parent.isOnEmptyLine = nil }
                return
            }

            let text = textView.string as NSString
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
            let selected = text.substring(with: range)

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
            guard let textView = textView else { return }
            let text = textView.string
            let fullRange = NSRange(location: 0, length: (text as NSString).length)
            let storage = textView.textStorage!
            let theme = parent.theme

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

            for line in lines {
                let lineRange = NSRange(location: location, length: (line as NSString).length)

                // Headings
                if line.hasPrefix("# ") {
                    let headingFont = NSFont.systemFont(ofSize: theme.previewFontSize * 2.0, weight: .bold)
                    storage.addAttributes([
                        .font: headingFont,
                        .foregroundColor: NSColor.textColor
                    ], range: lineRange)
                    // Dim the "# " prefix
                    let prefixRange = NSRange(location: location, length: 2)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                } else if line.hasPrefix("## ") {
                    let headingFont = NSFont.systemFont(ofSize: theme.previewFontSize * 1.5, weight: .bold)
                    storage.addAttributes([
                        .font: headingFont,
                        .foregroundColor: NSColor.textColor
                    ], range: lineRange)
                    let prefixRange = NSRange(location: location, length: 3)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                } else if line.hasPrefix("### ") {
                    let headingFont = NSFont.systemFont(ofSize: theme.previewFontSize * 1.25, weight: .semibold)
                    storage.addAttributes([
                        .font: headingFont,
                        .foregroundColor: NSColor.textColor
                    ], range: lineRange)
                    let prefixRange = NSRange(location: location, length: 4)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                } else if line.hasPrefix("#### ") {
                    let headingFont = NSFont.systemFont(ofSize: theme.previewFontSize * 1.1, weight: .semibold)
                    storage.addAttributes([.font: headingFont], range: lineRange)
                    let prefixRange = NSRange(location: location, length: 5)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                }

                // Blockquote
                if line.hasPrefix("> ") {
                    let bqStyle = NSMutableParagraphStyle()
                    bqStyle.lineSpacing = theme.editorLineSpacing
                    bqStyle.headIndent = 20
                    bqStyle.firstLineHeadIndent = 20
                    storage.addAttributes([
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .paragraphStyle: bqStyle
                    ], range: lineRange)
                    let prefixRange = NSRange(location: location, length: 2)
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                }

                // Horizontal rule
                if line == "---" || line == "***" || line == "___" {
                    storage.addAttribute(.foregroundColor, value: NSColor.separatorColor, range: lineRange)
                }

                // List items
                if line.hasPrefix("- [ ] ") || line.hasPrefix("- [x] ") {
                    let prefixLen = 6
                    let prefixRange = NSRange(location: location, length: min(prefixLen, (line as NSString).length))
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    let prefixRange = NSRange(location: location, length: 2)
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: prefixRange)
                }

                // Numbered list
                if let match = line.range(of: #"^\d+\. "#, options: .regularExpression) {
                    let nsRange = NSRange(match, in: line)
                    let absRange = NSRange(location: location + nsRange.location, length: nsRange.length)
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: absRange)
                }

                location += (line as NSString).length + 1 // +1 for newline
            }

            // Inline patterns (across full text)
            applyInlinePattern(storage: storage, text: text, pattern: #"\*\*\*(.+?)\*\*\*"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.bold.union(.italic)), size: theme.previewFontSize) ?? baseFont, syntaxLen: 3)
            applyInlinePattern(storage: storage, text: text, pattern: #"\*\*(.+?)\*\*"#, font: NSFont.boldSystemFont(ofSize: theme.previewFontSize), syntaxLen: 2)
            applyInlinePattern(storage: storage, text: text, pattern: #"(?<!\*)\*([^*]+?)\*(?!\*)"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.italic), size: theme.previewFontSize) ?? baseFont, syntaxLen: 1)
            applyInlinePattern(storage: storage, text: text, pattern: #"__(.+?)__"#, font: NSFont.boldSystemFont(ofSize: theme.previewFontSize), syntaxLen: 2)
            applyInlinePattern(storage: storage, text: text, pattern: #"(?<!_)_([^_]+?)_(?!_)"#, font: NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.italic), size: theme.previewFontSize) ?? baseFont, syntaxLen: 1)

            // Strikethrough
            applyStrikethrough(storage: storage, text: text)

            // Inline code
            applyInlineCode(storage: storage, text: text)

            // Code blocks
            applyCodeBlocks(storage: storage, text: text)

            // Links
            applyLinks(storage: storage, text: text)

            storage.endEditing()
        }

        private func applyInlinePattern(storage: NSTextStorage, text: String, pattern: String, font: NSFont, syntaxLen: Int) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                let fullRange = match.range
                storage.addAttribute(.font, value: font, range: fullRange)

                // Dim syntax characters
                if syntaxLen > 0 {
                    let prefixRange = NSRange(location: fullRange.location, length: syntaxLen)
                    let suffixRange = NSRange(location: fullRange.location + fullRange.length - syntaxLen, length: syntaxLen)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
                }
            }
        }

        private func applyStrikethrough(storage: NSTextStorage, text: String) {
            guard let regex = try? NSRegularExpression(pattern: #"~~(.+?)~~"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: match.range)
                let prefixRange = NSRange(location: match.range.location, length: 2)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 2, length: 2)
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
            }
        }

        private func applyInlineCode(storage: NSTextStorage, text: String) {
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
                // Dim backticks
                let prefixRange = NSRange(location: match.range.location, length: 1)
                let suffixRange = NSRange(location: match.range.location + match.range.length - 1, length: 1)
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: prefixRange)
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: suffixRange)
            }
        }

        private func applyCodeBlocks(storage: NSTextStorage, text: String) {
            guard let regex = try? NSRegularExpression(pattern: #"```[\w]*\n[\s\S]*?```"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            let monoFont = NSFont(name: parent.theme.previewCodeFontName, size: parent.theme.previewCodeFontSize)
                ?? NSFont.monospacedSystemFont(ofSize: parent.theme.previewCodeFontSize, weight: .regular)

            for match in matches {
                storage.addAttributes([
                    .font: monoFont,
                    .backgroundColor: NSColor.quaternaryLabelColor
                ], range: match.range)
            }
        }

        private func applyLinks(storage: NSTextStorage, text: String) {
            guard let regex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)"#, options: []) else { return }
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

            for match in matches {
                if match.numberOfRanges >= 3 {
                    let textRange = match.range(at: 1)
                    let urlRange = match.range(at: 2)
                    let urlString = nsText.substring(with: urlRange)

                    // Style the link text
                    storage.addAttributes([
                        .foregroundColor: NSColor.controlAccentColor,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: textRange)

                    // Add link attribute
                    if let url = URL(string: urlString) {
                        storage.addAttribute(.link, value: url, range: textRange)
                    }

                    // Dim the brackets and URL portion
                    let openBracket = NSRange(location: match.range.location, length: 1)
                    let closeBracketAndUrl = NSRange(
                        location: textRange.location + textRange.length,
                        length: match.range.length - textRange.length - 1
                    )
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: openBracket)
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: closeBracketAndUrl)
                }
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

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let html = generateHTML(from: text)
        webView.loadHTMLString(html, baseURL: nil)
    }

    private func generateHTML(from markdown: String) -> String {
        let isDark = theme.appearance == .dark || (theme.appearance == .system && NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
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
                padding-left: 16px;
                color: \(isDark ? "#aaaaaa" : "#666666");
                margin: 0.5em 0;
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
        var result = escapeHTML(text)

        // Images ![]()
        result = result.replacingOccurrences(
            of: #"!\[([^\]]*)\]\(([^)]+)\)"#,
            with: "<img src=\"$2\" alt=\"$1\">",
            options: .regularExpression
        )

        // Links []()
        result = result.replacingOccurrences(
            of: #"\[([^\]]+)\]\(([^)]+)\)"#,
            with: "<a href=\"$2\">$1</a>",
            options: .regularExpression
        )

        // Bold + Italic
        result = result.replacingOccurrences(
            of: #"\*\*\*(.+?)\*\*\*"#,
            with: "<strong><em>$1</em></strong>",
            options: .regularExpression
        )

        // Bold
        result = result.replacingOccurrences(
            of: #"\*\*(.+?)\*\*"#,
            with: "<strong>$1</strong>",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"__(.+?)__"#,
            with: "<strong>$1</strong>",
            options: .regularExpression
        )

        // Italic
        result = result.replacingOccurrences(
            of: #"(?<!\*)\*([^*]+?)\*(?!\*)"#,
            with: "<em>$1</em>",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"(?<!_)_([^_]+?)_(?!_)"#,
            with: "<em>$1</em>",
            options: .regularExpression
        )

        // Strikethrough
        result = result.replacingOccurrences(
            of: #"~~(.+?)~~"#,
            with: "<del>$1</del>",
            options: .regularExpression
        )

        // Inline code
        result = result.replacingOccurrences(
            of: #"`([^`]+)`"#,
            with: "<code>$1</code>",
            options: .regularExpression
        )

        return result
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
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - Raw Code Editor

struct RawCodeEditor: NSViewRepresentable {
    @Binding var text: String
    var theme: Theme
    @Binding var formattingAction: MarkdownFormatting?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = NSTextView()

        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = NSFont(name: theme.editorFontName, size: theme.editorFontSize)
            ?? NSFont.monospacedSystemFont(ofSize: theme.editorFontSize, weight: .regular)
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

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = theme.editorLineSpacing
        textView.defaultParagraphStyle = paragraphStyle

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor

        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if textView.string != text {
            let ranges = textView.selectedRanges
            textView.string = text
            textView.selectedRanges = ranges
        }

        if let action = formattingAction {
            context.coordinator.applyFormatting(action, to: textView)
            DispatchQueue.main.async { self.formattingAction = nil }
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RawCodeEditor
        weak var textView: NSTextView?

        init(_ parent: RawCodeEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }

        func applyFormatting(_ formatting: MarkdownFormatting, to textView: NSTextView) {
            let range = textView.selectedRange()
            let nsText = textView.string as NSString
            let selected = nsText.substring(with: range)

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
        }
    }
}
