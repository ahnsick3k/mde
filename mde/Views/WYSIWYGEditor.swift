import SwiftUI
import AppKit
import ImageIO

private extension NSAttributedString.Key {
    static let mdeDecorationKind = NSAttributedString.Key("mdeDecorationKind")
    static let mdeDecorationLabel = NSAttributedString.Key("mdeDecorationLabel")
    static let mdeDecorationColor = NSAttributedString.Key("mdeDecorationColor")
    static let mdeDecorationImage = NSAttributedString.Key("mdeDecorationImage")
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
            guard let kind = textStorage.attribute(.mdeDecorationKind, at: paragraphRange.location, effectiveRange: nil) as? String else {
                return
            }
            let color = textStorage.attribute(.mdeDecorationColor, at: paragraphRange.location, effectiveRange: nil) as? NSColor
                ?? .secondaryLabelColor

            switch kind {
            case "image":
                guard let image = textStorage.attribute(.mdeDecorationImage, at: paragraphRange.location, effectiveRange: nil) as? NSImage else {
                    return
                }
                // 예약된 줄 높이(lineRect) 안에 aspect-fit. 창 크기 변경으로
                // 예약 높이가 어긋나도 다음 줄을 덮지 않게 lineRect로 캡한다.
                let displaySize = LivePreviewLogic.imageDisplaySize(
                    imageSize: image.size,
                    maxWidth: lineRect.width,
                    maxHeight: lineRect.height
                )
                guard displaySize.width > 0, displaySize.height > 0 else { return }
                let imageRect = NSRect(
                    x: origin.x + lineRect.minX,
                    y: origin.y + lineRect.minY,
                    width: displaySize.width,
                    height: displaySize.height
                )
                image.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: color.alphaComponent)
            
            case "checkbox":
                // 글리프(☐/☑)는 작아서 누르기 어려우므로 SF Symbol 아이콘으로 크게 그린다.
                let checked = (textStorage.attribute(.mdeDecorationLabel, at: paragraphRange.location, effectiveRange: nil) as? String) == "checked"
                let symbolName = checked ? "checkmark.square.fill" : "square"
                // paletteColors 단일 색은 모든 레이어를 같은 색으로 채워
                // 빈 사각형이 꽉 차고 체크가 사라진다. 계층 색으로 레이어를 살린다.
                let configuration = NSImage.SymbolConfiguration(pointSize: 18, weight: .regular)
                    .applying(NSImage.SymbolConfiguration(hierarchicalColor: color))
                if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                    .withSymbolConfiguration(configuration) {
                    let rect = NSRect(
                        x: origin.x + lineRect.minX + 2,
                        y: origin.y + lineRect.midY - (image.size.height / 2),
                        width: image.size.width,
                        height: image.size.height
                    )
                    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
                }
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

/// 단독 이미지 줄 렌더링용 캐시. 경로+수정시각 키, ImageIO 썸네일로
/// 다운스케일해 큰 원본을 메모리에 올리지 않는다.
private final class LivePreviewImageCache {
    static let shared = LivePreviewImageCache()

    private var cache: [String: NSImage] = [:]
    private let maxThumbnailPixelSize = 1600
    private let maxEntries = 32

    func image(at url: URL) -> NSImage? {
        let path = url.path
        guard let modified = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date else {
            return nil
        }
        let key = "\(path)|\(modified.timeIntervalSince1970)"
        if let cached = cache[key] {
            return cached
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxThumbnailPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
        if cache.count >= maxEntries {
            cache.removeAll()
        }
        cache[key] = image
        return image
    }
}

private final class TyporaTextView: NSTextView {
    override var acceptsFirstResponder: Bool { true }

    /// true를 반환하면 클릭을 소비한 것으로 보고 기본 선택 동작을 하지 않는다.
    /// (비활성 줄 체크박스 decoration 토글용)
    var onMouseDown: ((NSEvent) -> Bool)?

    override func mouseDown(with event: NSEvent) {
        if onMouseDown?(event) == true {
            return
        }
        super.mouseDown(with: event)
    }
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
        textView.onMouseDown = { [weak coordinator = context.coordinator, weak textView] event in
            guard let coordinator, let textView else { return false }
            return coordinator.handleMouseDown(event, in: textView)
        }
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

        // 한글 IME 조합 중에는 텍스트 교체/재스타일이 조합을 깨뜨리므로
        // 조합이 끝난 뒤의 업데이트에서 반영한다.
        guard !textView.hasMarkedText() else { return }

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
        private let numberedRegex = try! NSRegularExpression(pattern: "^(\\s*)(\\d+[.)])\\s+")
        private let quoteRegex = try! NSRegularExpression(pattern: "^(\\s{0,3})(>\\s?)+")
        private let hrRegex = try! NSRegularExpression(pattern: "^\\s{0,3}(([-*_])(?:\\s*\\2){2,})\\s*$")
        private let tableRowRegex = try! NSRegularExpression(pattern: "^\\|(.+)\\|\\s*$")
        private let tableSepRegex = try! NSRegularExpression(pattern: "^\\|[\\s:]*-{3,}[\\s:]*")
        private let imageRegex = try! NSRegularExpression(pattern: "!\\[([^\\]]*)\\]\\(([^\\)]+)\\)")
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

            // IME 조합 중 재스타일 금지. 조합 확정 시 textDidChange가 다시 와서 반영된다.
            guard !textView.hasMarkedText() else { return }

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
            guard let textView = notification.object as? NSTextView, !textView.hasMarkedText() else { return }
            let activeLine = activeLineRange(in: textView)
            guard !NSEqualRanges(activeLine, lastActiveLineRange) else { return }
            restyleParagraphs(in: textView, touching: [lastActiveLineRange, activeLine])
            syncFindState(in: textView)
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // IME 조합 중 Enter/Tab은 조합 확정용이므로 기본 동작에 맡긴다.
            guard !textView.hasMarkedText() else { return false }
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                return handleListContinuation(in: textView)
            case #selector(NSResponder.insertTab(_:)):
                return handleTableNavigation(in: textView, forward: true)
            case #selector(NSResponder.insertBacktab(_:)):
                return handleTableNavigation(in: textView, forward: false)
            default:
                return false
            }
        }

        /// 리스트/체크박스/번호/인용 줄에서 Enter 시 다음 접두사를 자동 삽입하고,
        /// 빈 항목에서는 접두사를 제거해 리스트를 종료한다.
        private func handleListContinuation(in textView: NSTextView) -> Bool {
            let selection = textView.selectedRange()
            guard selection.length == 0 else { return false }
            let nsText = textView.string as NSString
            guard nsText.length > 0, selection.location <= nsText.length else { return false }

            let probe = min(selection.location, nsText.length - 1)
            let lineRange = nsText.lineRange(for: NSRange(location: probe, length: 0))
            let visibleRange = trimmedVisibleRange(for: lineRange, in: nsText)
            let caretOffset = selection.location - visibleRange.location
            guard caretOffset >= 0, caretOffset <= visibleRange.length else { return false }

            let lineText = nsText.substring(with: visibleRange)
            guard let continuation = LivePreviewLogic.continuation(forLine: lineText, caretOffset: caretOffset) else {
                return false
            }

            switch continuation {
            case .insert(let text):
                textView.insertText(text, replacementRange: selection)
            case .exitList(let prefixLength):
                let removeRange = NSRange(
                    location: visibleRange.location,
                    length: min(prefixLength, visibleRange.length)
                )
                textView.insertText("", replacementRange: removeRange)
            }
            return true
        }

        /// 표 안에서 Tab/Shift+Tab으로 셀 사이를 이동한다.
        private func handleTableNavigation(in textView: NSTextView, forward: Bool) -> Bool {
            let selection = textView.selectedRange()
            guard let navigation = LivePreviewLogic.tableNavigation(
                in: textView.string,
                caret: selection.location,
                forward: forward
            ) else { return false }

            switch navigation {
            case .select(let range):
                textView.setSelectedRange(range)
                textView.scrollRangeToVisible(range)
            case .appendRow(let insertAt, let rowText, let selectionInRow):
                textView.insertText(rowText, replacementRange: NSRange(location: insertAt, length: 0))
                let range = NSRange(
                    location: insertAt + selectionInRow.location,
                    length: selectionInRow.length
                )
                textView.setSelectedRange(range)
                textView.scrollRangeToVisible(range)
            }
            return true
        }

        /// 비활성 줄의 ☐/☑ decoration 영역 클릭 시 체크 상태를 토글한다.
        /// 그 외 클릭은 false를 반환해 일반 텍스트 선택이 그대로 동작한다.
        fileprivate func handleMouseDown(_ event: NSEvent, in textView: TyporaTextView) -> Bool {
            guard event.clickCount == 1,
                  event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
                  !textView.hasMarkedText(),
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return false }

            let nsText = textView.string as NSString
            guard nsText.length > 0 else { return false }

            let pointInView = textView.convert(event.locationInWindow, from: nil)
            let pointInContainer = NSPoint(
                x: pointInView.x - textView.textContainerInset.width,
                y: pointInView.y - textView.textContainerInset.height
            )
            var fraction: CGFloat = 0
            let charIndex = layoutManager.characterIndex(
                for: pointInContainer,
                in: textContainer,
                fractionOfDistanceBetweenInsertionPoints: &fraction
            )
            let safeIndex = min(max(charIndex, 0), nsText.length - 1)
            let paragraphRange = nsText.paragraphRange(for: NSRange(location: safeIndex, length: 0))

            // 활성 줄은 마커가 그대로 보이므로 토글 대상이 아니다.
            let selection = textView.selectedRange()
            let selectionProbe = NSRange(location: selection.location, length: max(selection.length, 1))
            guard !paragraphRange.intersects(selectionProbe) else { return false }

            let visibleRange = trimmedVisibleRange(for: paragraphRange, in: nsText)
            guard visibleRange.length > 0 else { return false }
            let lineText = nsText.substring(with: visibleRange)
            guard let toggle = LivePreviewLogic.checkboxToggle(inLine: lineText) else { return false }

            // 클릭이 이 줄의 세로 범위 안이고, 콘텐츠 시작점 왼쪽의
            // 체크박스 decoration 영역(최대 36pt)인지 확인한다.
            let contentCharIndex = min(
                visibleRange.location + toggle.contentOffset,
                visibleRange.location + visibleRange.length - 1
            )
            let contentGlyphIndex = layoutManager.glyphIndexForCharacter(at: contentCharIndex)
            let lineRect = layoutManager.lineFragmentRect(forGlyphAt: contentGlyphIndex, effectiveRange: nil)
            guard pointInContainer.y >= lineRect.minY, pointInContainer.y <= lineRect.maxY else { return false }

            let contentX: CGFloat
            if toggle.contentOffset < visibleRange.length {
                contentX = layoutManager.boundingRect(
                    forGlyphRange: NSRange(location: contentGlyphIndex, length: 1),
                    in: textContainer
                ).minX
            } else {
                contentX = lineRect.minX + 24
            }
            guard pointInContainer.x < contentX, pointInContainer.x >= contentX - 36 else { return false }

            let replaceRange = NSRange(
                location: visibleRange.location + toggle.range.location,
                length: toggle.range.length
            )
            textView.window?.makeFirstResponder(textView)
            textView.insertText(toggle.replacement, replacementRange: replaceRange)
            return true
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
            guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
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
            guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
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
            guard !textView.hasMarkedText() else { return }
            textView.defaultParagraphStyle = baseParagraphStyle()
            textView.typingAttributes = typingAttributesForActiveLine(in: textView)
        }

        /// 활성 줄 서식과 맞는 typingAttributes.
        /// 제목 줄에서 새 글자가 작은 글씨로 들어갔다가 튀는 현상을 막는다.
        /// 인라인 서식(굵게 등) 내부 타이핑까지는 추적하지 않는다.
        private func typingAttributesForActiveLine(in textView: NSTextView) -> [NSAttributedString.Key: Any] {
            let nsText = textView.string as NSString
            guard nsText.length > 0 else { return renderedBaseAttributes(alpha: 1) }

            let lineRange = activeLineRange(in: textView)
            let visibleRange = trimmedVisibleRange(for: lineRange, in: nsText)
            guard visibleRange.length > 0 else { return renderedBaseAttributes(alpha: 1) }
            let lineText = nsText.substring(with: visibleRange)
            let caretOffset = textView.selectedRange().location - visibleRange.location

            if let match = headingRegex.firstMatch(in: lineText, options: [], range: lineText.nsRange) {
                let prefixLength = match.range(at: 1).length + 1
                guard caretOffset >= prefixLength else { return markerTypingAttributes() }
                var attributes = headingAttributes(level: match.range(at: 1).length, alpha: 1)
                attributes[.paragraphStyle] = baseParagraphStyle()
                return attributes
            }
            if let match = quoteRegex.firstMatch(in: lineText, options: [], range: lineText.nsRange) {
                guard caretOffset >= match.range.length else { return markerTypingAttributes() }
                return [
                    .font: italicFont(from: renderedFont()),
                    .foregroundColor: secondaryTextColor(1),
                    .paragraphStyle: baseParagraphStyle()
                ]
            }
            for regex in [taskRegex, numberedRegex, bulletRegex] {
                if let match = regex.firstMatch(in: lineText, options: [], range: lineText.nsRange) {
                    if caretOffset < match.range.length {
                        return markerTypingAttributes()
                    }
                    break
                }
            }
            return renderedBaseAttributes(alpha: 1)
        }

        private func markerTypingAttributes() -> [NSAttributedString.Key: Any] {
            var attributes = markerAttributes(alpha: 1)
            attributes[.paragraphStyle] = baseParagraphStyle()
            return attributes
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

            // Live Preview: 활성 줄도 rendered 서식을 즉시 적용하고,
            // 마커(#, **, -, > 등)만 옅게 표시한다. 비활성 줄은 마커를 숨기고
            // decoration(불릿/체크박스/인용선)으로 대체한다.
            storage.setAttributes(renderedBaseAttributes(alpha: alpha), range: paragraphRange)
            guard visibleRange.length > 0 else { return }

            if hrRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) != nil {
                if isActiveLine {
                    storage.addAttributes(markerAttributes(alpha: alpha), range: visibleRange)
                } else {
                    storage.addAttributes(hiddenMarkerAttributes(), range: visibleRange)
                    storage.addAttributes([
                        .mdeDecorationKind: "hr",
                        .mdeDecorationColor: ruleColor(alpha)
                    ], range: paragraphRange)
                }
                return
            }

            // Table rows: use monospace font, color pipe characters.
            // 구분행은 옅게. 활성/비활성 동일하게 표시해 흔들림을 없앤다.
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
                            .foregroundColor: isSeparator ? secondaryTextColor(alpha) : linkColor(alpha)
                        ], range: pipeRange)
                    }
                }
                return
            }

            // 단독 이미지 줄: 로컬 파일이면 본문 문자열을 바꾸지 않고
            // 줄 높이 예약 + 레이아웃 매니저 그리기로 렌더링한다.
            // 원격 URL/파일 없음이면 아래 일반 스타일(alt 링크 + 경로 옅게)로 폴백.
            if let standalone = LivePreviewLogic.standaloneImage(inLine: paragraphText),
               let imageURL = LivePreviewLogic.localImageURL(path: standalone.path, baseURL: parent.baseURL),
               let image = LivePreviewImageCache.shared.image(at: imageURL) {
                let containerWidth = textView.textContainer?.size.width ?? 0
                let availableWidth: CGFloat
                if containerWidth > 0, containerWidth < 10000 {
                    availableWidth = containerWidth
                } else {
                    availableWidth = max(textView.bounds.width - textView.textContainerInset.width * 2, 100)
                }
                let displaySize = LivePreviewLogic.imageDisplaySize(
                    imageSize: image.size,
                    maxWidth: availableWidth,
                    maxHeight: 320
                )
                let font = renderedFont()
                let textLineHeight = ceil(font.ascender - font.descender + font.leading)
                    + parent.theme.editorLineSpacing
                let reservedHeight = max(displaySize.height, textLineHeight)

                let imageParagraphStyle = baseParagraphStyle()
                imageParagraphStyle.minimumLineHeight = reservedHeight
                storage.addAttributes([.paragraphStyle: imageParagraphStyle], range: paragraphRange)

                if isActiveLine {
                    // 활성 줄은 문법을 옅게 보여주고 이미지는 숨긴다.
                    // minimumLineHeight에서 baseline 배분이 불확실해
                    // 문법+이미지 동시 표시 시 겹침 위험이 있기 때문.
                    // 높이는 그대로 유지해 화면 점프는 없다.
                    storage.addAttributes(renderedTextAttributes(alpha: alpha), range: visibleRange)
                    applyRenderedInlineStyling(
                        in: paragraphText,
                        visibleRange: visibleRange,
                        contentRange: visibleRange,
                        storage: storage,
                        alpha: alpha,
                        markersVisible: true,
                        baseFont: renderedFont()
                    )
                } else {
                    storage.addAttributes(hiddenMarkerAttributes(), range: visibleRange)
                    storage.addAttributes([
                        .mdeDecorationKind: "image",
                        .mdeDecorationImage: image,
                        // Focus Mode alpha를 그리기 fraction으로 전달
                        .mdeDecorationColor: NSColor.black.withAlphaComponent(alpha)
                    ], range: paragraphRange)
                }
                return
            }

            var contentRange = visibleRange
            var contentAttributes = renderedTextAttributes(alpha: alpha)
            var prefixRange: NSRange?
            var decorationKind: String?
            var decorationLabel: String?
            var decorationColor: NSColor?
            var targetIndent: CGFloat = 0
            let paragraphStyle = baseParagraphStyle()

            if let match = headingRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = min(match.range(at: 1).length + 1, visibleRange.length)
                prefixRange = globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location)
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
                prefixRange = globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location)
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                targetIndent = 28
                decorationKind = "checkbox"
                decorationLabel = checked ? "checked" : "unchecked"
                decorationColor = secondaryTextColor(alpha)
                if checked {
                    contentAttributes[.foregroundColor] = secondaryTextColor(alpha)
                    contentAttributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    contentAttributes[.strikethroughColor] = secondaryTextColor(alpha)
                }
            } else if let match = numberedRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                prefixRange = globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location)
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                targetIndent = 28
                decorationKind = "marker"
                decorationLabel = (paragraphText as NSString).substring(with: match.range(at: 2))
                decorationColor = secondaryTextColor(alpha)
            } else if let match = bulletRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                prefixRange = globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location)
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                targetIndent = 24
                decorationKind = "marker"
                decorationLabel = "•"
                decorationColor = secondaryTextColor(alpha)
            } else if let match = quoteRegex.firstMatch(in: paragraphText, options: [], range: paragraphText.nsRange) {
                let prefixLength = match.range.length
                prefixRange = globalRange(NSRange(location: 0, length: prefixLength), offsetBy: visibleRange.location)
                contentRange = NSRange(
                    location: visibleRange.location + prefixLength,
                    length: max(visibleRange.length - prefixLength, 0)
                )
                targetIndent = 20
                decorationKind = "quote"
                decorationColor = secondaryTextColor(alpha)
                contentAttributes[.font] = italicFont(from: renderedFont())
                contentAttributes[.foregroundColor] = secondaryTextColor(alpha)
            }

            if targetIndent > 0 {
                paragraphStyle.headIndent = targetIndent
                if isActiveLine, let prefixRange {
                    // 보이는 접두사 너비만큼 첫 줄 들여쓰기를 줄여
                    // 콘텐츠 시작 위치가 비활성 때와 크게 어긋나지 않게 한다.
                    let prefixText = nsText.substring(with: prefixRange)
                    let prefixWidth = (prefixText as NSString)
                        .size(withAttributes: [.font: renderedFont()]).width
                    paragraphStyle.firstLineHeadIndent = max(0, targetIndent - prefixWidth)
                } else {
                    paragraphStyle.firstLineHeadIndent = targetIndent
                }
            }

            storage.addAttributes([.paragraphStyle: paragraphStyle], range: paragraphRange)
            if contentRange.length > 0 {
                storage.addAttributes(contentAttributes, range: contentRange)
                applyRenderedInlineStyling(
                    in: paragraphText,
                    visibleRange: visibleRange,
                    contentRange: contentRange,
                    storage: storage,
                    alpha: alpha,
                    markersVisible: isActiveLine,
                    baseFont: contentAttributes[.font] as? NSFont ?? renderedFont()
                )
            }
            if let prefixRange, prefixRange.length > 0 {
                storage.addAttributes(
                    isActiveLine ? markerAttributes(alpha: alpha) : hiddenMarkerAttributes(),
                    range: prefixRange
                )
            }
            // 활성 줄에서는 마커가 직접 보이므로 decoration을 중복 표시하지 않는다.
            if !isActiveLine, let decorationKind, let decorationColor {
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

        /// 인라인 서식 적용. markersVisible이면(활성 줄) 마커를 옅게 표시하고,
        /// 아니면(비활성 줄) 숨긴다. 이미지는 위젯 없이 alt만 링크 스타일,
        /// 나머지 기호/경로는 양쪽 모두 옅게 표시한다.
        private func applyRenderedInlineStyling(
            in paragraphText: String,
            visibleRange: NSRange,
            contentRange: NSRange,
            storage: NSTextStorage,
            alpha: CGFloat,
            markersVisible: Bool,
            baseFont: NSFont
        ) {
            let contentLocalRange = NSRange(
                location: contentRange.location - visibleRange.location,
                length: contentRange.length
            )
            guard contentLocalRange.length > 0 else { return }

            let markerAttrs = markersVisible ? markerAttributes(alpha: alpha) : hiddenMarkerAttributes()
            var protectedRanges: [NSRange] = []

            applyMatches(regex: imageRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let altRange = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 2)
                let trailing = NSRange(location: altRange.upperBound, length: match.range.upperBound - altRange.upperBound)
                let dimAttrs = markerAttributes(alpha: alpha)
                storage.addAttributes(dimAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(dimAttrs, range: globalRange(trailing, offsetBy: visibleRange.location))
                if altRange.length > 0 {
                    storage.addAttributes(
                        linkAttributes(alpha: alpha, font: baseFont),
                        range: globalRange(altRange, offsetBy: visibleRange.location)
                    )
                }
            }

            applyMatches(regex: codeRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 1)
                let closing = NSRange(location: inner.upperBound, length: 1)
                storage.addAttributes(markerAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(markerAttrs, range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(codeAttributes(alpha: alpha), range: globalRange(inner, offsetBy: visibleRange.location))
            }

            applyMatches(regex: linkRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let textRange = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 1)
                let trailing = NSRange(location: textRange.upperBound, length: match.range.upperBound - textRange.upperBound)
                storage.addAttributes(markerAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(markerAttrs, range: globalRange(trailing, offsetBy: visibleRange.location))
                storage.addAttributes(
                    linkAttributes(alpha: alpha, font: baseFont),
                    range: globalRange(textRange, offsetBy: visibleRange.location)
                )
            }

            applyMatches(regex: strikeRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1)
                let opening = NSRange(location: match.range.location, length: 2)
                let closing = NSRange(location: inner.upperBound, length: 2)
                storage.addAttributes(markerAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(markerAttrs, range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(
                    strikeAttributes(alpha: alpha, font: baseFont),
                    range: globalRange(inner, offsetBy: visibleRange.location)
                )
            }

            applyMatches(regex: boldRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                let opening = NSRange(location: match.range.location, length: 2)
                let closing = NSRange(location: inner.upperBound, length: 2)
                storage.addAttributes(markerAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(markerAttrs, range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(
                    boldAttributes(alpha: alpha, font: baseFont),
                    range: globalRange(inner, offsetBy: visibleRange.location)
                )
            }

            applyMatches(regex: italicRegex, in: paragraphText, searchRange: contentLocalRange, ignoring: &protectedRanges) { match in
                let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                let opening = NSRange(location: match.range.location, length: 1)
                let closing = NSRange(location: inner.upperBound, length: 1)
                storage.addAttributes(markerAttrs, range: globalRange(opening, offsetBy: visibleRange.location))
                storage.addAttributes(markerAttrs, range: globalRange(closing, offsetBy: visibleRange.location))
                storage.addAttributes(
                    italicAttributes(alpha: alpha, font: baseFont),
                    range: globalRange(inner, offsetBy: visibleRange.location)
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

        private func boldAttributes(alpha: CGFloat, font: NSFont) -> [NSAttributedString.Key: Any] {
            [
                .font: boldFont(from: font),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func italicAttributes(alpha: CGFloat, font: NSFont) -> [NSAttributedString.Key: Any] {
            [
                .font: italicFont(from: font),
                .foregroundColor: editorTextColor(alpha)
            ]
        }

        private func strikeAttributes(alpha: CGFloat, font: NSFont) -> [NSAttributedString.Key: Any] {
            [
                .font: font,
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

        private func linkAttributes(alpha: CGFloat, font: NSFont) -> [NSAttributedString.Key: Any] {
            [
                .font: font,
                .foregroundColor: linkColor(alpha),
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ]
        }

        /// 활성 줄에서 마커를 옅게 표시할 때 쓰는 속성
        private func markerAttributes(alpha: CGFloat) -> [NSAttributedString.Key: Any] {
            [
                .font: renderedFont(),
                .foregroundColor: secondarySyntaxColor(alpha)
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
