import SwiftUI
import AppKit

struct LiveEditorView: View {
    @EnvironmentObject var appState: AppState
    @State private var isCodeView = false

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
                Button(action: {
                    if appState.preferredColorScheme == .dark {
                        appState.preferredColorScheme = .light
                        appState.theme.appearance = .light
                    } else {
                        appState.preferredColorScheme = .dark
                        appState.theme.appearance = .dark
                    }
                }) {
                    Image(systemName: appState.preferredColorScheme == .dark ? "moon.fill" : "sun.max.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help(appState.preferredColorScheme == .dark ? "Switch to Light" : "Switch to Dark")

                // Preview/Code toggle
                Button(action: { isCodeView.toggle() }) {
                    Image(systemName: isCodeView ? "eye" : "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help(isCodeView ? "Switch to Preview" : "Switch to Code")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Editor content
            if appState.selectedFile != nil && !(appState.selectedFile!.isDirectory) {
                if isCodeView {
                    RawCodeEditor(
                        text: $appState.currentContent,
                        theme: appState.theme,
                        formattingAction: $appState.formattingAction
                    )
                } else {
                    LiveMarkdownTextEditor(
                        text: $appState.currentContent,
                        theme: appState.theme,
                        formattingAction: $appState.formattingAction
                    )
                }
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
    }
}

// MARK: - Live Markdown Editor (WYSIWYG)

struct LiveMarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    var theme: Theme
    @Binding var formattingAction: MarkdownFormatting?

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
