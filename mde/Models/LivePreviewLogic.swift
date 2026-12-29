import Foundation

/// Live Preview 편집의 순수 로직.
/// NSTextView에 의존하지 않아 단위 테스트로 검증할 수 있다.
/// 모든 offset/range는 NSString(UTF-16) 기준이다.
enum LivePreviewLogic {

    // MARK: - 리스트/인용 Enter 연속

    enum ListContinuation: Equatable {
        /// 커서 위치에 삽입할 텍스트 (줄바꿈 + 다음 접두사)
        case insert(String)
        /// 빈 항목에서 Enter: 줄 시작부터 이 길이만큼 제거해 리스트를 종료한다
        case exitList(prefixLength: Int)
    }

    private static let taskRegex = try! NSRegularExpression(pattern: "^(\\s*)([-+*])\\s+\\[( |x|X)\\]\\s+")
    private static let bulletRegex = try! NSRegularExpression(pattern: "^(\\s*)([-+*])\\s+")
    private static let numberedRegex = try! NSRegularExpression(pattern: "^(\\s*)(\\d+)([.)])\\s+")
    private static let quoteRegex = try! NSRegularExpression(pattern: "^(\\s{0,3})((?:>\\s?)+)")

    /// 한 줄(줄바꿈 제외)과 그 줄 안에서의 커서 offset으로 Enter 동작을 결정한다.
    /// 리스트/인용 줄이 아니거나 커서가 접두사 안에 있으면 nil (기본 줄바꿈).
    static func continuation(forLine line: String, caretOffset: Int) -> ListContinuation? {
        let nsLine = line as NSString
        let fullRange = NSRange(location: 0, length: nsLine.length)
        guard caretOffset >= 0, caretOffset <= nsLine.length else { return nil }

        let prefixLength: Int
        let nextPrefix: String

        if let match = taskRegex.firstMatch(in: line, options: [], range: fullRange) {
            prefixLength = match.range.length
            let indent = nsLine.substring(with: match.range(at: 1))
            let marker = nsLine.substring(with: match.range(at: 2))
            nextPrefix = "\(indent)\(marker) [ ] "
        } else if let match = numberedRegex.firstMatch(in: line, options: [], range: fullRange) {
            prefixLength = match.range.length
            let indent = nsLine.substring(with: match.range(at: 1))
            guard let number = Int(nsLine.substring(with: match.range(at: 2))), number < Int.max else {
                return nil
            }
            let delimiter = nsLine.substring(with: match.range(at: 3))
            nextPrefix = "\(indent)\(number + 1)\(delimiter) "
        } else if let match = bulletRegex.firstMatch(in: line, options: [], range: fullRange) {
            prefixLength = match.range.length
            let indent = nsLine.substring(with: match.range(at: 1))
            let marker = nsLine.substring(with: match.range(at: 2))
            nextPrefix = "\(indent)\(marker) "
        } else if let match = quoteRegex.firstMatch(in: line, options: [], range: fullRange) {
            prefixLength = match.range.length
            let indent = nsLine.substring(with: match.range(at: 1))
            let quoteMarks = nsLine.substring(with: match.range(at: 2))
            let depth = quoteMarks.filter { $0 == ">" }.count
            nextPrefix = indent + String(repeating: "> ", count: max(depth, 1))
        } else {
            return nil
        }

        guard caretOffset >= prefixLength else { return nil }

        let content = nsLine.substring(from: prefixLength)
        if content.trimmingCharacters(in: .whitespaces).isEmpty {
            // 빈 항목: 접두사와 남은 공백까지 지워 일반 줄로 만든다
            return .exitList(prefixLength: nsLine.length)
        }
        return .insert("\n" + nextPrefix)
    }

    // MARK: - 체크박스 토글

    struct CheckboxToggle: Equatable {
        /// 줄 안 기준, 대괄호 안 문자([ ]의 공백 또는 x)의 range
        let range: NSRange
        /// 교체할 문자 ("x" 또는 " ")
        let replacement: String
        /// 줄 안 기준, 콘텐츠가 시작되는 offset (접두사 길이)
        let contentOffset: Int
    }

    /// 체크박스 줄이면 토글 정보를, 아니면 nil을 반환한다.
    static func checkboxToggle(inLine line: String) -> CheckboxToggle? {
        let nsLine = line as NSString
        let fullRange = NSRange(location: 0, length: nsLine.length)
        guard let match = taskRegex.firstMatch(in: line, options: [], range: fullRange) else {
            return nil
        }
        let stateRange = match.range(at: 3)
        let current = nsLine.substring(with: stateRange)
        return CheckboxToggle(
            range: stateRange,
            replacement: current.lowercased() == "x" ? " " : "x",
            contentOffset: match.range.length
        )
    }

    // MARK: - 표 Tab 셀 이동

    enum TableNavigation: Equatable {
        /// 이 range를 선택 상태로 만든다 (셀 내용 선택)
        case select(NSRange)
        /// 마지막 셀에서 Tab: insertAt에 rowText를 삽입하고,
        /// 삽입 텍스트 안 selectionInRow 위치에 커서를 둔다
        case appendRow(insertAt: Int, rowText: String, selectionInRow: NSRange)
    }

    private struct TableLine {
        let contentRange: NSRange // 줄바꿈 제외
        let text: String
        let isSeparator: Bool
        let cellSelections: [NSRange] // 문서 기준 range
        let cellInnerRanges: [NSRange] // 문서 기준, 파이프 사이 range
    }

    private static let separatorCellRegex = try! NSRegularExpression(pattern: "^:?-{3,}:?$")

    /// 문서 전체와 커서 위치로 Tab/Shift+Tab 이동 대상을 결정한다.
    /// 표 줄이 아니거나 더 이동할 셀이 없으면 nil (기본 동작).
    /// 이스케이프된 파이프(\|)는 셀 구분자로 취급한다 (간소화).
    static func tableNavigation(in text: String, caret: Int, forward: Bool) -> TableNavigation? {
        let nsText = text as NSString
        guard caret >= 0, caret <= nsText.length, nsText.length > 0 else { return nil }

        let lines = splitLines(nsText)
        guard let currentIndex = lines.firstIndex(where: {
            caret >= $0.contentRange.location && caret <= $0.contentRange.location + $0.contentRange.length
        }) else { return nil }

        guard let current = tableLine(from: lines[currentIndex]) else { return nil }

        // 현재 줄을 포함하는 연속된 표 블록 수집
        var blockStart = currentIndex
        while blockStart > 0, tableLine(from: lines[blockStart - 1]) != nil {
            blockStart -= 1
        }
        var blockEnd = currentIndex
        while blockEnd + 1 < lines.count, tableLine(from: lines[blockEnd + 1]) != nil {
            blockEnd += 1
        }
        let block: [TableLine] = (blockStart...blockEnd).compactMap { tableLine(from: lines[$0]) }
        let currentBlockIndex = currentIndex - blockStart
        let dataRows = block.filter { !$0.isSeparator }
        guard !dataRows.isEmpty else { return nil }

        if current.isSeparator {
            if forward {
                // 구분행 다음 데이터 행의 첫 셀, 없으면 새 행 추가
                let after = block[(currentBlockIndex + 1)...].first { !$0.isSeparator }
                if let after, let first = after.cellSelections.first {
                    return .select(first)
                }
                return appendRowNavigation(block: block, columnCount: dataRows[0].cellSelections.count)
            } else {
                let before = block[..<currentBlockIndex].last { !$0.isSeparator }
                if let before, let last = before.cellSelections.last {
                    return .select(last)
                }
                return nil
            }
        }

        // 데이터 행 셀들을 순서대로 펼친 목록에서 현재 셀 위치 찾기
        var flatSelections: [NSRange] = []
        var currentFlatIndex: Int?
        for row in dataRows {
            let isCurrentRow = row.contentRange.location == current.contentRange.location
            for (cellIndex, inner) in row.cellInnerRanges.enumerated() {
                if isCurrentRow, currentFlatIndex == nil {
                    let isLastCell = cellIndex == row.cellInnerRanges.count - 1
                    // 커서가 셀 내부(또는 마지막 파이프 뒤)에 있으면 이 셀
                    if caret <= inner.location + inner.length || isLastCell {
                        currentFlatIndex = flatSelections.count
                    }
                }
                flatSelections.append(row.cellSelections[cellIndex])
            }
        }
        guard let flatIndex = currentFlatIndex else { return nil }

        if forward {
            if flatIndex + 1 < flatSelections.count {
                return .select(flatSelections[flatIndex + 1])
            }
            return appendRowNavigation(block: block, columnCount: dataRows[0].cellSelections.count)
        } else {
            guard flatIndex > 0 else { return nil }
            return .select(flatSelections[flatIndex - 1])
        }
    }

    private static func appendRowNavigation(block: [TableLine], columnCount: Int) -> TableNavigation {
        let lastLine = block[block.count - 1]
        let insertAt = lastLine.contentRange.location + lastLine.contentRange.length
        let columns = max(columnCount, 1)
        let rowText = "\n|" + String(repeating: "  |", count: columns)
        // rowText: "\n|  |..." 첫 셀 내부 공백 사이( offset 3 )에 커서
        return .appendRow(
            insertAt: insertAt,
            rowText: rowText,
            selectionInRow: NSRange(location: 3, length: 0)
        )
    }

    private struct RawLine {
        let contentRange: NSRange
        let text: String
    }

    private static func splitLines(_ nsText: NSString) -> [RawLine] {
        var lines: [RawLine] = []
        var index = 0
        while index < nsText.length {
            let paragraph = nsText.paragraphRange(for: NSRange(location: index, length: 0))
            var contentLength = paragraph.length
            let paragraphText = nsText.substring(with: paragraph)
            if paragraphText.hasSuffix("\r\n") {
                contentLength -= 2
            } else if paragraphText.hasSuffix("\n") {
                contentLength -= 1
            }
            let contentRange = NSRange(location: paragraph.location, length: max(contentLength, 0))
            lines.append(RawLine(contentRange: contentRange, text: nsText.substring(with: contentRange)))
            index = paragraph.location + paragraph.length
            if paragraph.length == 0 { break }
        }
        return lines
    }

    /// 표 줄이면 셀 정보를, 아니면 nil. 앞뒤 공백은 허용한다.
    private static func tableLine(from raw: RawLine) -> TableLine? {
        let trimmed = raw.text.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("|"), trimmed.hasSuffix("|") else { return nil }

        let nsLine = raw.text as NSString
        var pipeOffsets: [Int] = []
        for i in 0..<nsLine.length where nsLine.character(at: i) == 124 { // "|"
            pipeOffsets.append(i)
        }
        guard pipeOffsets.count >= 2 else { return nil }

        var innerRanges: [NSRange] = []
        var selections: [NSRange] = []
        var isSeparator = true
        for cell in 0..<(pipeOffsets.count - 1) {
            let innerStart = pipeOffsets[cell] + 1
            let innerLength = pipeOffsets[cell + 1] - innerStart
            let innerLocal = NSRange(location: innerStart, length: innerLength)
            let innerText = nsLine.substring(with: innerLocal)
            let trimmedCell = innerText.trimmingCharacters(in: .whitespaces)
            if separatorCellRegex.firstMatch(
                in: trimmedCell,
                options: [],
                range: NSRange(location: 0, length: (trimmedCell as NSString).length)
            ) == nil {
                isSeparator = false
            }
            innerRanges.append(NSRange(
                location: raw.contentRange.location + innerLocal.location,
                length: innerLocal.length
            ))
            selections.append(cellSelection(innerText: innerText, innerLocal: innerLocal, lineOffset: raw.contentRange.location))
        }

        return TableLine(
            contentRange: raw.contentRange,
            text: raw.text,
            isSeparator: isSeparator,
            cellSelections: selections,
            cellInnerRanges: innerRanges
        )
    }

    /// 셀 내부에서 앞뒤 공백을 제외한 선택 range. 빈 셀이면 공백 사이 커서.
    private static func cellSelection(innerText: String, innerLocal: NSRange, lineOffset: Int) -> NSRange {
        let nsInner = innerText as NSString
        var start = 0
        var end = nsInner.length
        while start < end, isSpace(nsInner.character(at: start)) { start += 1 }
        while end > start, isSpace(nsInner.character(at: end - 1)) { end -= 1 }
        if start == end {
            let caret = innerLocal.location + min(1, innerLocal.length)
            return NSRange(location: lineOffset + caret, length: 0)
        }
        return NSRange(location: lineOffset + innerLocal.location + start, length: end - start)
    }

    private static func isSpace(_ character: unichar) -> Bool {
        character == 32 || character == 9 // space, tab
    }

    // MARK: - 단독 이미지 줄

    struct StandaloneImage: Equatable {
        let alt: String
        let path: String
    }

    private static let standaloneImageRegex = try! NSRegularExpression(
        pattern: "^\\s*!\\[([^\\]]*)\\]\\((?:<([^>]+)>|([^)\\s]+))(?:\\s+\"[^\"]*\")?\\)\\s*$"
    )

    /// 줄 전체가 이미지 문법 하나뿐이면 alt/path를, 아니면 nil.
    static func standaloneImage(inLine line: String) -> StandaloneImage? {
        let nsLine = line as NSString
        let fullRange = NSRange(location: 0, length: nsLine.length)
        guard let match = standaloneImageRegex.firstMatch(in: line, options: [], range: fullRange) else {
            return nil
        }
        let alt = nsLine.substring(with: match.range(at: 1))
        let pathRange = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
        guard pathRange.location != NSNotFound else { return nil }
        return StandaloneImage(alt: alt, path: nsLine.substring(with: pathRange))
    }

    /// 로컬 파일 경로만 URL로 해석한다. 원격 URL(http/https/data 등)은 nil.
    /// 상대경로는 baseURL(현재 파일 폴더) 기준, 절대경로와 file:// 허용.
    static func localImageURL(path: String, baseURL: URL?) -> URL? {
        let decoded = path.removingPercentEncoding ?? path
        let lowered = decoded.lowercased()
        if lowered.hasPrefix("file://") {
            return URL(string: decoded)
        }
        // scheme이 있으면 원격으로 보고 건드리지 않는다 (단, Windows 드라이브 표기는 제외 대상 아님)
        if let schemeRange = decoded.range(of: "://"),
           schemeRange.lowerBound != decoded.startIndex {
            return nil
        }
        if lowered.hasPrefix("data:") {
            return nil
        }
        let expanded = (decoded as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded)
        }
        guard let baseURL else { return nil }
        return baseURL.appendingPathComponent(expanded)
    }

    /// aspect-fit 표시 크기. 원본보다 키우지 않고 maxWidth/maxHeight 안에 맞춘다.
    static func imageDisplaySize(imageSize: CGSize, maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, maxWidth > 0, maxHeight > 0 else {
            return .zero
        }
        let scale = min(1, maxWidth / imageSize.width, maxHeight / imageSize.height)
        return CGSize(
            width: (imageSize.width * scale).rounded(),
            height: (imageSize.height * scale).rounded()
        )
    }
}
