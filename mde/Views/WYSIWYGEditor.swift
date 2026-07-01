import SwiftUI
import AppKit

private extension NSAttributedString.Key {
    static let mdeDecorationKind = NSAttributedString.Key("mdeDecorationKind")
    static let mdeDecorationLabel = NSAttributedString.Key("mdeDecorationLabel")
    static let mdeDecorationColor = NSAttributedString.Key("mdeDecorationColor")
}

private extension NSRange {
    var upperBound: Int { location + length }

    func intersects(_ other: NSRange) -> Bool {
        guard location != NSNotFound, other.location != NSNotFound else { return false }
        return max(location, other.location) < min(upperBound, other.upperBound)
    }
}

private extension String {
    var nsRange: NSRange {
        NSRange(location: 0, length: (self as NSString).length)
    }
}

private extension CodableColor {
    func resolvedNSColor(default defaultColor: NSColor, isBackground: Bool = false) -> NSColor {
        if red == -1 {
            return isBackground ? defaultColor : .clear
        }
        if red == -2 {
            return defaultColor
        }
        return NSColor(
            calibratedRed: CGFloat(red),
            green: CGFloat(green),
            blue: CGFloat(blue),
            alpha: CGFloat(opacity)
        )
    }
}

private extension NSColor {
    static func mdeHex(_ hex: String, fallback: NSColor = .controlAccentColor) -> NSColor {
        var sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitized.hasPrefix("#") {
            sanitized.removeFirst()
        }
        guard sanitized.count == 6, let value = Int(sanitized, radix: 16) else {
            return fallback
        }

        return NSColor(
            calibratedRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    func multipliedAlpha(_ factor: CGFloat) -> NSColor {
        guard factor < 1 else { return self }
        return withAlphaComponent(alphaComponent * factor)
    }
}

private final class TyporaLayoutManager: NSLayoutManager {
    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)

        guard let textStorage else { return }
        let nsText = textStorage.string as NSString

        enumerateLineFragments(forGlyphRange: glyphsToShow) { [weak self] lineRect, _, _, glyphRange, _ in
            guard let self else { return }
            let charRange = self.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            guard charRange.location < nsText.length else { return }

            let paragraphRange = nsText.paragraphRange(for: NSRange(location: charRange.location, length: 0))
            guard charRange.location == paragraphRange.location else { return }
            guard let kind = textStorage.attribute(.mdeDecorationKind, at: paragraphRange.location, effectiveRange: nil) as? String,
                  let color = textStorage.attribute(.mdeDecorationColor, at: paragraphRange.location, effectiveRange: nil) as? NSColor else {
                return
            }

            switch kind {
            case "marker":
                let label = (textStorage.attribute(.mdeDecorationLabel, at: paragraphRange.location, effectiveRange: nil) as? String) ?? "•"
                let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: color
                ]
                let size = (label as NSString).size(withAttributes: attributes)
                let point = NSPoint(
                    x: origin.x + lineRect.minX + 4,
                    y: origin.y + lineRect.midY - (size.height / 2)
                )
                (label as NSString).draw(at: point, withAttributes: attributes)
            case "quote":
                let path = NSBezierPath()
                let x = origin.x + lineRect.minX + 7
                path.move(to: NSPoint(x: x, y: origin.y + lineRect.minY + 2))
                path.line(to: NSPoint(x: x, y: origin.y + lineRect.maxY - 2))
                path.lineWidth = 2
                color.setStroke()
                path.stroke()
            case "hr":
                let path = NSBezierPath()
                let y = origin.y + lineRect.midY
                path.move(to: NSPoint(x: origin.x + lineRect.minX + 6, y: y))
                path.line(to: NSPoint(x: origin.x + lineRect.maxX - 6, y: y))
                path.lineWidth = 1
                color.setStroke()
                path.stroke()
            default:
                break
            }
        }
    }
}

private final class TyporaTextView: NSTextView {
    override var acceptsFirstResponder: Bool { true }
}

struct WYSIWYGStyleConfiguration: Equatable {
    let theme: Theme
    let isDark: Bool
    let focusMode: Bool
    let zoomLevel: CGFloat
}

struct WYSIWYGEditor: NSViewRepresentable {
    @Binding var markdown: String
    var theme: Theme
    @Binding var formattingAction: MarkdownFormatting?
    var isDark: Bool
    var focusMode: Bool
    var zoomLevel: CGFloat
    var baseURL: URL?
    var isFindPresented: Bool
    var findQuery: String
    var replaceText: String
    var isFindCaseSensitive: Bool
    var findActionRequest: FindReplaceActionRequest?
    var onFindResult: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textStorage = NSTextStorage()
        let layoutManager = TyporaLayoutManager()
        let textContainer = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = theme.wordWrap
        textContainer.containerSize = NSSize(
            width: theme.wordWrap ? 0 : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textContainer.lineFragmentPadding = 0

        textStorage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(textContainer)

        let textView = TyporaTextView(frame: .zero, textContainer: textContainer)
        textView.delegate = context.coordinator
        textView.allowsUndo = true
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsImageEditing = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !theme.wordWrap
        textView.autoresizingMask = theme.wordWrap ? [.width] : []
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 36, height: 24)
        textView.string = markdown

        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = !theme.wordWrap
        scrollView.drawsBackground = true

        context.coordinator.textView = textView
        context.coordinator.lastStyleConfiguration = styleConfiguration
        context.coordinator.configureAppearance(of: scrollView, textView: textView)
        // Delay restyleAll until view is attached to window (appearance context available)
        DispatchQueue.main.async {
            context.coordinator.restyleAll(in: textView)
            context.coordinator.syncFindState(in: textView, forceRefresh: true)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.configureAppearance(of: scrollView, textView: textView)

        if let textContainer = textView.textContainer {
            let wrapChanged = textContainer.widthTracksTextView != theme.wordWrap
            if wrapChanged {
                textContainer.widthTracksTextView = theme.wordWrap
                textContainer.containerSize = NSSize(
                    width: theme.wordWrap ? 0 : CGFloat.greatestFiniteMagnitude,
                    height: CGFloat.greatestFiniteMagnitude
                )
                textView.isHorizontallyResizable = !theme.wordWrap
                textView.autoresizingMask = theme.wordWrap ? [.width] : []
                scrollView.hasHorizontalScroller = !theme.wordWrap
            }
        }

        var needsFullRestyle = coordinator.lastStyleConfiguration != styleConfiguration

        if textView.string != markdown {
            coordinator.isProgrammaticChange = true
            let priorSelection = coordinator.clampedSelectionRanges(for: textView.selectedRanges, in: markdown)
            textView.string = markdown
            textView.selectedRanges = priorSelection
            coordinator.isProgrammaticChange = false
            needsFullRestyle = true
        }

        if needsFullRestyle {
            coordinator.restyleAll(in: textView)
            coordinator.lastStyleConfiguration = styleConfiguration
        } else {
            coordinator.refreshTypingAttributes(in: textView)
        }

        if let action = formattingAction {
            coordinator.applyFormatting(action, to: textView)
            DispatchQueue.main.async {
                self.formattingAction = nil
            }
        }

        coordinator.syncFindState(in: textView, forceRefresh: needsFullRestyle)
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.textView?.delegate = nil
    }

    private var styleConfiguration: WYSIWYGStyleConfiguration {
        WYSIWYGStyleConfiguration(theme: theme, isDark: isDark, focusMode: focusMode, zoomLevel: zoomLevel)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: WYSIWYGEditor
        weak var textView: NSTextView?
        var lastStyleConfiguration: WYSIWYGStyleConfiguration?
        var isProgrammaticChange = false

        private var matchRanges: [NSRange] = []
        private var currentMatchIndex = -1
        private var lastFindQuery = ""
        private var lastFindCaseSensitive = false
        private var lastFindPresented = false
        private var lastSearchedText = ""
        private var lastHandledFindActionID: UUID?
        private var lastActiveLineRange = NSRange(location: NSNotFound, length: 0)
        private var pendingEditedRange: NSRange?
        private var pendingReplacement: String?
        private var flushObserver: Any?

         private let headingRegex = try! NSRegularExpression(pattern: "^(#{1,6})\\s+(.*)$")
        private let taskRegex = try! NSRegularExpression(pattern: "^(\\s*)([-+*])\\s+\\[( |x|X)\\]\\s+")
        private let bulletRegex = try! NSRegularExpression(pattern: "^(\\s*)([-+*])\\s+")
        private let numberedRegex = try! NSRegularExpression(pattern: "^(\\s*)(\\d+\\.)\\s+")
        private let quoteRegex = try! NSRegularExpression(pattern: "^(\\s{0,3})(>\\s?)+")
        private let hrRegex = try! NSRegularExpression(pattern: "^\\s{0,3}(([-*_])(?:\\s*\\2){2,})\\s*$")
        private let tableRowRegex = try! NSRegularExpression(pattern: "^\\|(.+)\\|\\s*$")
        private let tableSepRegex = try! NSRegularExpression(pattern: "^\\|[\\s:]*-{3,}[\\s:]*")
        private let codeRegex = try! NSRegularExpression(pattern: "`([^`\\n]+)`")
        private let linkRegex = try! NSRegularExpression(pattern: "(?<!!)\\[([^\\]]+)\\]\\(([^\\)]+)\\)")
        private let strikeRegex = try! NSRegularExpression(pattern: "~~([^~\\n]+)~~")
        private let boldRegex = try! NSRegularExpression(pattern: "(?:\\*\\*([^*\\n]+)\\*\\*)|(?:__([^_\\n]+)__)")
        private let italicRegex = try! NSRegularExpression(pattern: "(?<!\\*)\\*([^*\\n]+)\\*(?!\\*)|(?<!_)_([^_\\n]+)_(?!_)")

        init(_ parent: WYSIWYGEditor) {
            self.parent = parent
            super.init()
            flushObserver = NotificationCenter.default.addObserver(
                forName: .mdeFlushContent,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                self?.flushContent(request: notification.object as? EditorContentSyncRequest)
            }
        }

        deinit {
            if let flushObserver {
                NotificationCenter.default.removeObserver(flushObserver)
            }
        }

        func configureAppearance(of scrollView: NSScrollView, textView: NSTextView) {
            let appearance = NSAppearance(named: parent.isDark ? .darkAqua : .aqua)
            scrollView.appearance = appearance
            textView.appearance = appearance

            let background = parent.theme.editorBackground.resolvedNSColor(
                default: parent.isDark
                    ? NSColor(calibratedWhite: 0.11, alpha: 1)
                    : .white,
                isBackground: true
            )
            let accent = NSColor.mdeHex(parent.theme.accentColorHex)

            scrollView.backgroundColor = background
            textView.backgroundColor = background
            textView.drawsBackground = true
            textView.insertionPointColor = accent
            // Explicit textColor as safety net for any unstyled text
            textView.textColor = parent.isDark
                ? NSColor(calibratedWhite: 0.9, alpha: 1)
                : NSColor(calibratedWhite: 0.1, alpha: 1)
        }

        func flushContent(request: EditorContentSyncRequest? = nil) {
            request?.resolve(with: textView?.string ?? parent.markdown)
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            pendingEditedRange = NSRange(location: affectedCharRange.location, length: (replacementString as NSString?)?.length ?? 0)
            pendingReplacement = replacementString
            return true
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, !isProgrammaticChange else { return }
            parent.markdown = textView.string

            let currentLine = activeLineRange(in: textView)
            var targets: [NSRange] = [currentLine]
            if lastActiveLineRange.location != NSNotFound {
                targets.append(lastActiveLineRange)
            }
            if let pendingEditedRange {
                targets.append(pendingEditedRange)
                if pendingReplacement?.contains("\n") == true {
                    let nsText = textView.string as NSString
                    let location = max(0, pendingEditedRange.location - 1)
                    let upperBound = min(nsText.length, pendingEditedRange.upperBound + 1)
                    targets.append(NSRange(location: location, length: max(0, upperBound - location)))
                }
            }
            restyleParagraphs(in: textView, touching: targets)

            pendingEditedRange = nil
            pendingReplacement = nil
            if parent.isFindPresented {
                syncFindState(in: textView, forceRefresh: true)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let activeLine = activeLineRange(in: textView)
            guard !NSEqualRanges(activeLine, lastActiveLineRange) else { return }
            restyleParagraphs(in: textView, touching: [lastActiveLineRange, activeLine])
            syncFindState(in: textView)
        }

        func syncFindState(in textView: NSTextView, forceRefresh: Bool = false) {
            guard parent.isFindPresented else {
                if lastFindPresented || !matchRanges.isEmpty {
                    matchRanges = []
                    currentMatchIndex = -1
                    applyFindHighlights(in: textView)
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

        func restyleAll(in textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            let nsText = textView.string as NSString
            guard nsText.length > 0 else { return }

            let activeLine = activeLineRange(in: textView)
            let activeParagraph = activeParagraphRange(in: textView)

            storage.beginEditing()
            var index = 0
            while index < nsText.length {
                let paragraphRange = nsText.paragraphRange(for: NSRange(location: index, length: 0))
                styleParagraph(paragraphRange, activeLine: activeLine, activeParagraph: activeParagraph, in: textView)
                index = paragraphRange.upperBound
                if paragraphRange.length == 0 { break }
            }
            storage.endEditing()

            lastActiveLineRange = activeLine
            refreshTypingAttributes(in: textView)
        }

        func restyleParagraphs(in textView: NSTextView, touching targetRanges: [NSRange]) {
            guard let storage = textView.textStorage else { return }
            let nsText = textView.string as NSString
            let paragraphs = paragraphRanges(in: nsText, touching: targetRanges)
            guard !paragraphs.isEmpty else {
                lastActiveLineRange = activeLineRange(in: textView)
                refreshTypingAttributes(in: textView)
                return
            }

            let activeLine = activeLineRange(in: textView)
            let activeParagraph = activeParagraphRange(in: textView)
            storage.beginEditing()
            for paragraphRange in paragraphs {
                styleParagraph(paragraphRange, activeLine: activeLine, activeParagraph: activeParagraph, in: textView)
            }
            storage.endEditing()

            lastActiveLineRange = activeLine
            refreshTypingAttributes(in: textView)
        }

        func refreshTypingAttributes(in textView: NSTextView) {
            textView.defaultParagraphStyle = baseParagraphStyle()
            textView.typingAttributes = rawBaseAttributes(alpha: 1)
        }

        func applyFormatting(_ formatting: MarkdownFormatting, to textView: NSTextView) {
            let range = textView.selectedRange()
            let nsText = textView.string as NSString
            guard range.location != NSNotFound, range.upperBound <= nsText.length else { return }
            let selected = range.length > 0 ? nsText.substring(with: range) : ""

            let replacement: String
            let caretOffset: Int

            switch formatting {
            case .bold:
                replacement = "**\(selected)**"
                caretOffset = selected.isEmpty ? 2 : replacement.count
            case .italic:
                replacement = "_\(selected)_"
                caretOffset = selected.isEmpty ? 1 : replacement.count
            case .strikethrough:
                replacement = "~~\(selected)~~"
                caretOffset = selected.isEmpty ? 2 : replacement.count
            case .heading1:
                replacement = "# \(selected)"
                caretOffset = replacement.count
            case .heading2:
                replacement = "## \(selected)"
                caretOffset = replacement.count
            case .heading3:
                replacement = "### \(selected)"
                caretOffset = replacement.count
            case .codeInline:
                replacement = "`\(selected)`"
                caretOffset = selected.isEmpty ? 1 : replacement.count
            case .codeBlock:
                replacement = "```\n\(selected)\n```"
                caretOffset = selected.isEmpty ? 4 : replacement.count
            case .bulletList:
                replacement = "- \(selected)"
                caretOffset = replacement.count
            case .numberedList:
                replacement = "1. \(selected)"
                caretOffset = replacement.count
            case .taskList:
                replacement = "- [ ] \(selected)"
                caretOffset = replacement.count
            case .link:
                replacement = "[\(selected.isEmpty ? "text" : selected)](url)"
                caretOffset = selected.isEmpty ? 1 : replacement.count
            case .image:
                replacement = "![\(selected.isEmpty ? "alt" : selected)](url)"
                caretOffset = selected.isEmpty ? 2 : replacement.count
            case .blockquote:
                replacement = "> \(selected)"
                caretOffset = replacement.count
            case .horizontalRule:
                replacement = "\n---\n"
                caretOffset = replacement.count
            case .table:
                replacement = "| Header 1 | Header 2 |\n| --- | --- |\n| Cell 1 | Cell 2 |"
                caretOffset = replacement.count
            }

            textView.insertText(replacement, replacementRange: range)
            if selected.isEmpty {
                textView.setSelectedRange(NSRange(location: range.location + caretOffset, length: 0))
            }
            parent.markdown = textView.string
            restyleAll(in: textView)
            syncFindState(in: textView, forceRefresh: true)
        }

        private func refreshMatches(in textView: NSTextView) {
            matchRanges = []
            currentMatchIndex = -1
            applyFindHighlights(in: textView)

            guard parent.isFindPresented, !parent.findQuery.isEmpty else {
                parent.onFindResult(0, 0)
                return
            }

            matchRanges = findMatches(
                in: textView.string,
                query: parent.findQuery,
                caseSensitive: parent.isFindCaseSensitive
            )
            currentMatchIndex = matchRanges.isEmpty ? -1 : 0
            applyFindHighlights(in: textView)

            if currentMatchIndex >= 0 {
                revealCurrentMatch(in: textView, focusEditor: false)
            } else {
                parent.onFindResult(0, 0)
            }
        }

        private func applyFindHighlights(in textView: NSTextView) {
            guard let layoutManager = textView.layoutManager else { return }
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            if fullRange.length > 0 {
                layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
            }

            guard !matchRanges.isEmpty else { return }
            for (index, range) in matchRanges.enumerated() {
                let color = index == currentMatchIndex
                    ? NSColor.controlAccentColor.withAlphaComponent(0.32)
                    : NSColor.systemYellow.withAlphaComponent(0.26)
                layoutManager.addTemporaryAttributes([.backgroundColor: color], forCharacterRange: range)
            }
        }

        private func findMatches(in text: String, query: String, caseSensitive: Bool) -> [NSRange] {
            guard !query.isEmpty else { return [] }
            let nsText = text as NSString
            let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
            var ranges: [NSRange] = []
            var searchRange = NSRange(location: 0, length: nsText.length)

            while searchRange.location < nsText.length {
                let found = nsText.range(of: query, options: options, range: searchRange)
                if found.location == NSNotFound { break }
                ranges.append(found)
                let nextLocation = found.location + max(found.length, 1)
                if nextLocation >= nsText.length { break }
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
            applyFindHighlights(in: textView)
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
            textView.insertText(parent.replaceText, replacementRange: matchRanges[currentMatchIndex])
            parent.markdown = textView.string
            restyleAll(in: textView)
            refreshMatches(in: textView)
        }

        private func replaceAllMatches(in textView: NSTextView) {
            guard !matchRanges.isEmpty, let storage = textView.textStorage else { return }
            storage.beginEditing()
            for range in matchRanges.reversed() {
                storage.replaceCharacters(in: range, with: parent.replaceText)
            }
            storage.endEditing()
            textView.didChangeText()
            parent.markdown = textView.string
            restyleAll(in: textView)
            refreshMatches(in: textView)
        }

        private func paragraphRanges(in nsText: NSString, touching targetRanges: [NSRange]) -> [NSRange] {
            guard nsText.length > 0 else { return [] }
            var paragraphs: [NSRange] = []

            for target in targetRanges where target.location != NSNotFound {
                var safeStart = min(max(target.location, 0), max(nsText.length - 1, 0))
                if safeStart == nsText.length, nsText.length > 0 {
                    safeStart = nsText.length - 1
                }
                let safeLength = max(target.length, 0)
                let endLocation = min(max(target.location + safeLength, safeStart), nsText.length)
                var paragraph = nsText.paragraphRange(for: NSRange(location: safeStart, length: 0))
                while true {
                    paragraphs.append(paragraph)
                    if paragraph.upperBound >= endLocation || paragraph.upperBound >= nsText.length {
                        break
                    }
                    paragraph = nsText.paragraphRange(for: NSRange(location: paragraph.upperBound, length: 0))
                }
            }

            let sorted = paragraphs.sorted {
                $0.location == $1.location ? $0.length < $1.length : $0.location < $1.location
            }

            var merged: [NSRange] = []
            for range in sorted {
                guard let last = merged.last else {
                    merged.append(range)
                    continue
                }
                if last.intersects(range) || last.upperBound == range.location {
                    merged[merged.count - 1] = NSRange(
                        location: last.location,
                        length: max(last.upperBound, range.upperBound) - last.location
                    )
                } else {
                    merged.append(range)
                }
            }
            return merged
        }

        private func styleParagraph(_ paragraphRange: NSRange, activeLine: NSRange, activeParagraph: NSRange, in textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            let nsText = textView.string as NSString
            guard paragraphRange.location >= 0, paragraphRange.upperBound <= nsText.length else { return }
            let visibleRange = trimmedVisibleRange(for: paragraphRange, in: nsText)
            let paragraphText = visibleRange.length > 0 && visibleRange.upperBound <= nsText.length
                ? nsText.substring(with: visibleRange) : ""
            let isActiveLine = paragraphRange.intersects(activeLine)
            let alpha: CGFloat = parent.focusMode && !paragraphRange.intersects(activeParagraph) ? 0.3 : 1

            if isActiveLine {
                storage.setAttributes(rawBaseAttributes(alpha: alpha), range: paragraphRange)
                applyRawSyntaxTint(in: paragraphText, visibleRange: visibleRange, storage: storage, alpha: alpha)
                return
            }

            storage.setAttributes(renderedBaseAttributes(alpha: alpha), range: paragraphRange)
            guard visibleRange.length > 0 else { return }

            if hrRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil {
                storage.addAttributes(hiddenMarkerAttributes(), range: visibleRange)
                storage.addAttributes([
                    .mdeDecorationKind: "hr",
                    .mdeDecorationColor: ruleColor(alpha)
                ], range: paragraphRange)
                return
            }

            // Table rows: use monospace font, color pipe characters
            if tableRowRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil ||
               tableSepRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil {
                let tableFont = codeFont()
                let isSeparator = tableSepRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil
                storage.addAttributes([
                    .font: tableFont,
                    .foregroundColor: isSeparator ? secondaryTextColor(alpha) : editorTextColor(alpha)
                ], range: visibleRange)
                // Color pipe characters
                let pipeValue = UInt16(124)
                let nsParaText = paragraphText as NSString
                for i in 0..<nsParaText.length {
                    if nsParaText.character(at: i) == pipeValue {
                        let pipeRange = NSRange(location: visibleRange.location + i, length: 1)
                        storage.addAttributes([
                            .foregroundColor: linkColor(alpha)
                        ], range: pipeRange)
                    }
                }
                return
            }

            var contentRange = visibleRange
            var contentAttributes = renderedTextAttributes(alpha: alpha)
            var hiddenPrefixRanges: [NSRange] = []
            var decorationKind: String?
            var decorationLabel: String?
            var decorationColor: NSColor?
            let paragraphStyle = baseParagraphStyle()

            if let match = headingRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = min(match.range(at: 1).length + 1, visibleRange.length)
                hiddenPrefixRanges.append(globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location))
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                contentAttributes = headingAttributes(level: match.range(at: 1).length, alpha: alpha)
            } else if let match = taskRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let checked = (paragraphText as NSString)
                    .substring(with: match.range(at: 3))
                    .lowercased() == "x"
                let prefixLength = match.range.length
                hiddenPrefixRanges.append(globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location))
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                paragraphStyle.firstLineHeadIndent = 24
                paragraphStyle.headIndent = 24
                decorationKind = "marker"
                decorationLabel = checked ? "☑" : "☐"
                decorationColor = secondaryTextColor(alpha)
            } else if let match = numberedRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                hiddenPrefixRanges.append(globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location))
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                paragraphStyle.firstLineHeadIndent = 28
                paragraphStyle.headIndent = 28
                decorationKind = "marker"
                decorationLabel = (paragraphText as NSString).substring(with: match.range(at: 2))
                decorationColor = secondaryTextColor(alpha)
            } else if let match = bulletRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                hiddenPrefixRanges.append(globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location))
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                paragraphStyle.firstLineHeadIndent = 24
                paragraphStyle.headIndent = 24
                decorationKind = "marker"
                decorationLabel = "•"
                decorationColor = secondaryTextColor(alpha)
            } else if let match = quoteRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                hiddenPrefixRanges.append(globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location))
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                paragraphStyle.firstLineHeadIndent = 20
                paragraphStyle.headIndent = 20
                decorationKind = "quote"
                decorationColor = secondaryTextColor(alpha)
                contentAttributes[.font] = italicFont(from: renderedFont())
                contentAttributes[.foregroundColor] = secondaryTextColor(alpha)
            }

            storage.addAttributes([.paragraphStyle: paragraphStyle], range: paragraphRange)
            if contentRange.length > 0 {
                storage.addAttributes(contentAttributes, range: contentRange)
                applyRenderedInlineStyling(
                    in: paragraphText,
                    visibleRange: visibleRange,
                    contentRange: contentRange,
                    storage: storage,
                    alpha: alpha
                )
            }
            for range in hiddenPrefixRanges where range.length > 0 {
                storage.addAttributes(hiddenMarkerAttributes(), range: range)
            }
            if let decorationKind, let decorationColor {
                var attributes: [NSAttributedString.Key: Any] = [
                    .mdeDecorationKind: decorationKind,
                    .mdeDecorationColor: decorationColor
                ]
                if let decorationLabel {
                    attributes[.mdeDecorationLabel] = decorationLabel
                }
                storage.addAttributes(attributes, range: paragraphRange)
            }
        }

        private func applyRenderedInlineStyling(
            in paragraphText: String,
            visibleRange: NSRange,
            contentRange: NSRange,
            storage: NSTextStorage,
            alpha: CGFloat
        ) {
            let contentLocalRange = NSRange(
                location: contentRange.location - visibleRange.location,
                length: contentRange.length
            )
            guard contentLocalRange.length > 0 else { return }

            var protectedRanges: [NSRange] = []

            applyMatches(regex: codeRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 1)
                let closing = NSRange(location: inner.upperBound, length: 1)
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(codeAttributes(alpha: alpha), range: globalRange(inner, offsetBy: visibleRange.location))
            }

            applyMatches(regex: linkRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let textRange = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 1)
                let trailing = NSRange(location: textRange.upperBound, length: match.range.upperBound - textRange.upperBound)
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(trailing, offsetBy: visibleRange.location))
                storage.addAttributes(linkAttributes(alpha: alpha), range: globalRange(textRange, offsetBy: visibleRange.location))
            }

            applyMatches(regex: strikeRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 2)
                let closing = NSRange(location: inner.upperBound, length: 2)
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(strikeAttributes(alpha: alpha), range: globalRange(inner, offsetBy: visibleRange.location))
            }

            applyMatches(regex: boldRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                let opening = NSRange(location: match.range.location, length: 2)
                let closing = NSRange(location: inner.upperBound, length: 2)
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(boldAttributes(alpha: alpha), range: globalRange(inner, offsetBy: visibleRange.location))
            }

            applyMatches(regex: italicRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                let opening = NSRange(location: match.range.location, length: 1)
                let closing = NSRange(location: inner.upperBound, length: 1)
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(hiddenMarkerAttributes(), range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(italicAttributes(alpha: alpha), range: globalRange(inner, offsetBy: visibleRange.location))
            }
        }

        private func applyRawSyntaxTint(in paragraphText: String, visibleRange: NSRange, storage: NSTextStorage, alpha: CGFloat) {
            let syntaxColor = secondarySyntaxColor(alpha)
            var markerRanges: [NSRange] = []

            if let heading = headingRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: 0, length: min(heading.range(at: 1).length + 1, visibleRange.length)))
            }
            if let task = taskRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: 0, length: min(task.range.length, visibleRange.length)))
            } else if let numbered = numberedRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: 0, length: min(numbered.range.length, visibleRange.length)))
            } else if let bullet = bulletRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: 0, length: min(bullet.range.length, visibleRange.length)))
            } else if let quote = quoteRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: 0, length: min(quote.range.length, visibleRange.length)))
            } else if hrRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil {
                markerRanges.append(NSRange(location: 0, length: visibleRange.length))
            }

            for match in codeRegex.matches(in: paragraphText, options: [], range: paragraphText.nsRange) {
                markerRanges.append(NSRange(location: match.range.location, length: 1))
                markerRanges.append(NSRange(location: match.range.upperBound - 1, length: 1))
            }
            for match in linkRegex.matches(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let textRange = match.range(at: 1)
                markerRanges.append(NSRange(location: match.range.location, length: 1))
                markerRanges.append(NSRange(location: textRange.upperBound, length: match.range.upperBound - textRange.upperBound))
            }
            for match in strikeRegex.matches(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let inner = match.range(at: 1)
                markerRanges.append(NSRange(location: match.range.location, length: 2))
                markerRanges.append(NSRange(location: inner.upperBound, length: 2))
            }
            for match in boldRegex.matches(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                markerRanges.append(NSRange(location: match.range.location, length: 2))
                markerRanges.append(NSRange(location: inner.upperBound, length: 2))
            }
            for match in italicRegex.matches(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                markerRanges.append(NSRange(location: match.range.location, length: 1))
                markerRanges.append(NSRange(location: inner.upperBound, length: 1))
            }

            for markerRange in markerRanges where markerRange.length > 0 {
                storage.addAttributes(
                    [.foregroundColor: syntaxColor],
                    range: globalRange(markerRange, offsetBy: visibleRange.location)
                )
            }
        }

        private func applyMatches(
            regex: NSRegularExpression,
            in text: String,
            searchRange: NSRange,
            ignoring protectedRanges: inout [NSRange],
            handler: (NSTextCheckingResult) -> Void
        ) {
            for match in regex.matches(in: text, options: [], range: searchRange) {
                guard !protectedRanges.contains(where: { $0.intersects(match.range) }) else { continue }
                protectedRanges.append(match.range)
                handler(match)
            }
        }

        private func trimmedVisibleRange(for paragraphRange: NSRange, in nsText: NSString) -> NSRange {
            guard paragraphRange.length > 0 else { return paragraphRange }
            let paragraph = nsText.substring(with: paragraphRange)
            var trimLength = 0
            if paragraph.hasSuffix("\n") {
                trimLength += 1
            }
            if paragraph.hasSuffix("\r\n") {
                trimLength = 2
            }
            return NSRange(location: paragraphRange.location, length: max(paragraphRange.length - trimLength, 0))
        }

        private func globalRange(_ local: NSRange, offsetBy offset: Int) -> NSRange {
            NSRange(location: offset + local.location, length: local.length)
        }

        private func activeLineRange(in textView: NSTextView) -> NSRange {
            let nsText = textView.string as NSString
            guard nsText.length > 0 else { return NSRange(location: 0, length: 0) }
            var location = min(textView.selectedRange().location, nsText.length)
            if location == nsText.length, location > 0 {
                location -= 1
            }
            return nsText.lineRange(for: NSRange(location: location, length: 0))
        }

        private func activeParagraphRange(in textView: NSTextView) -> NSRange {
            let nsText = textView.string as NSString
            guard nsText.length > 0 else { return NSRange(location: 0, length: 0) }
            var location = min(textView.selectedRange().location, nsText.length)
            if location == nsText.length, location > 0 {
                location -= 1
            }
            return nsText.paragraphRange(for: NSRange(location: location, length: 0))
        }

        func clampedSelectionRanges(for ranges: [NSValue], in text: String) -> [NSValue] {
            let maxLength = (text as NSString).length
            return ranges.map { value in
                let range = value.rangeValue
                let safeLocation = min(range.location, maxLength)
                let safeLength = min(range.length, max(0, maxLength - safeLocation))
                return NSValue(range: NSRange(location: safeLocation, length: safeLength))
            }
        }

        private func baseParagraphStyle() -> NSMutableParagraphStyle {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = parent.theme.editorLineSpacing
            return style
        }

        private func rawFont() -> NSFont {
            let size = parent.theme.editorFontSize * parent.zoomLevel
            return NSFont(name: parent.theme.editorFontName, size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }

        private func renderedFont() -> NSFont {
            let size = parent.theme.previewFontSize * parent.zoomLevel
            return NSFont(name: parent.theme.previewFontName, size: size)
                ?? NSFont.systemFont(ofSize: size)
        }

        private func codeFont() -> NSFont {
            let size = parent.theme.previewCodeFontSize * parent.zoomLevel
            return NSFont(name: parent.theme.previewCodeFontName, size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }

        private func boldFont(from font: NSFont) -> NSFont {
            NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        }

        private func italicFont(from font: NSFont) -> NSFont {
            NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        }

        private func editorTextColor(_ alpha: CGFloat) -> NSColor {
            let resolved: NSColor
            if parent.theme.editorForeground.red == -2 || parent.theme.editorForeground.red == -1 {
                // Use explicit color based on dark/light to avoid dynamic color context issues
                resolved = parent.isDark
                    ? NSColor(calibratedWhite: 0.9, alpha: 1)
                    : NSColor(calibratedWhite: 0.1, alpha: 1)
            } else {
                resolved = parent.theme.editorForeground.resolvedNSColor(default: .textColor)
            }
            return resolved.multipliedAlpha(alpha)
        }

        private func secondaryTextColor(_ alpha: CGFloat) -> NSColor {
            (editorTextColor(alpha).blended(withFraction: 0.32, of: .secondaryLabelColor) ?? .secondaryLabelColor)
                .multipliedAlpha(alpha)
        }

        private func secondarySyntaxColor(_ alpha: CGFloat) -> NSColor {
            .secondaryLabelColor.multipliedAlpha(alpha)
        }

        private func ruleColor(_ alpha: CGFloat) -> NSColor {
            .separatorColor.multipliedAlpha(alpha)
        }

        private func codeBackgroundColor(_ alpha: CGFloat) -> NSColor {
            parent.isDark
                ? NSColor.white.withAlphaComponent(0.08 * alpha)
                : NSColor.black.withAlphaComponent(0.06 * alpha)
        }

        private func linkColor(_ alpha: CGFloat) -> NSColor {
            NSColor.mdeHex(parent.theme.accentColorHex).multipliedAlpha(alpha)
        }

        private func rawBaseAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: rawFont(),
                .foregroundColor: editorTextColor(alpha),
                .paragraphStyle: baseParagraphStyle()
            ]
        }

        private func renderedBaseAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: renderedFont(),
                .foregroundColor: editorTextColor(alpha),
                .paragraphStyle: baseParagraphStyle()
            ]
        }

        private func renderedTextAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: renderedFont(),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func headingAttributes(level: Int, alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            let baseSize = parent.theme.previewFontSize * parent.zoomLevel
            let multiplier: CGFloat
            switch level {
            case 1: multiplier = 1.8
            case 2: multiplier = 1.5
            case 3: multiplier = 1.28
            case 4: multiplier = 1.12
            default: multiplier = 1.0
            }
            return [
                .font: NSFont.systemFont(ofSize: baseSize * multiplier, weight: .bold),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func boldAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: boldFont(from: renderedFont()),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func italicAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: italicFont(from: renderedFont()),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func strikeAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: renderedFont(),
                .foregroundColor: editorTextColor(alpha),
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: editorTextColor(alpha)
            ]
        }

        private func codeAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: codeFont(),
                .foregroundColor: editorTextColor(alpha),
                .backgroundColor: codeBackgroundColor(alpha)
            ]
        }

        private func linkAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: renderedFont(),
                .foregroundColor: linkColor(alpha),
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ]
        }

        private func hiddenMarkerAttributes() -> [NSAttributedString.Key: Any] {
            [
                .font: NSFont.systemFont(ofSize: 0.1),
                .foregroundColor: NSColor.clear
            ]
        }
    }
}
