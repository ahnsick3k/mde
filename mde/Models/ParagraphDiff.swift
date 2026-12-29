import Foundation

struct ParagraphDiff {
    enum Kind { case added, deleted, modified }
    enum Filter: Hashable { case deletion, number, link, checkbox }
    struct Block: Equatable {
        let text: String
        let section: String?
    }
    struct Change {
        let kind: Kind
        let old: Block?
        let new: Block?
        // Ranges are UTF-16 offsets into the corresponding block text.
        let oldHighlights: [NSRange]
        let newHighlights: [NSRange]
        let filters: Set<Filter>
    }

    static func blocks(_ text: String) -> [Block] {
        let lines = text.components(separatedBy: .newlines)
        var result: [Block] = []
        var paragraph: [String] = []
        var section: String?
        var inFence = false
        var inTable = false
        func flush() {
            if !paragraph.isEmpty {
                result.append(Block(text: paragraph.joined(separator: "\n"), section: section))
                paragraph.removeAll()
            }
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flush()
                result.append(Block(text: line, section: section))
                inFence.toggle()
            } else if inFence {
                result.append(Block(text: line, section: section))
            } else if trimmed.isEmpty {
                flush(); inTable = false
            } else if trimmed.range(of: "^#{1,6}\\s+", options: .regularExpression) != nil {
                flush(); inTable = false
                section = trimmed
                result.append(Block(text: line, section: section))
            } else if trimmed.range(of: "^([-*+] |[0-9]+[.)] )", options: .regularExpression) != nil {
                flush(); inTable = false
                result.append(Block(text: line, section: section))
            } else if trimmed.hasPrefix("|") {
                if !inTable { flush() }
                inTable = true
                paragraph.append(line)
            } else {
                if inTable { flush(); inTable = false }
                paragraph.append(line)
            }
        }
        flush()
        return result
    }

    private static func matches<T: Equatable>(_ a: [T], _ b: [T]) -> [(Int, Int)] {
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        if !a.isEmpty && !b.isEmpty {
            for i in stride(from: a.count - 1, through: 0, by: -1) {
                for j in stride(from: b.count - 1, through: 0, by: -1) {
                    lengths[i][j] = a[i] == b[j] ? 1 + lengths[i + 1][j + 1] : max(lengths[i + 1][j], lengths[i][j + 1])
                }
            }
        }
        var i = 0, j = 0
        var result: [(Int, Int)] = []
        while i < a.count && j < b.count {
            if a[i] == b[j] { result.append((i, j)); i += 1; j += 1 }
            else if lengths[i + 1][j] >= lengths[i][j + 1] { i += 1 }
            else { j += 1 }
        }
        return result
    }

    private static func tokens(_ text: String) -> [(String, NSRange)] {
        let regex = try! NSRegularExpression(pattern: "[\\p{L}\\p{M}]+|[\\p{N}]+|[^\\s\\p{L}\\p{M}\\p{N}]")
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { (ns.substring(with: $0.range), $0.range) }
    }

    private static func highlights(_ old: String, _ new: String) -> ([NSRange], [NSRange]) {
        let a = tokens(old), b = tokens(new)
        let common = matches(a.map { $0.0 }, b.map { $0.0 })
        let ai = Set(common.map { $0.0 }), bi = Set(common.map { $0.1 })
        return (a.enumerated().filter { !ai.contains($0.offset) }.map { $0.element.1 },
                b.enumerated().filter { !bi.contains($0.offset) }.map { $0.element.1 })
    }

    private static func classify(_ old: String, _ new: String, kind: Kind) -> Set<Filter> {
        var result: Set<Filter> = kind == .deleted ? [.deletion] : []
        func values(_ pattern: String, _ text: String) -> [String] {
            let regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            let ns = text as NSString
            return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        }
        if values("[0-9]+(?:[.,][0-9]+)*%?", old) != values("[0-9]+(?:[.,][0-9]+)*%?", new) { result.insert(.number) }
        if values("!?\\[[^\\]]*\\]\\([^)]*\\)|https?://[^\\s)]+", old) != values("!?\\[[^\\]]*\\]\\([^)]*\\)|https?://[^\\s)]+", new) { result.insert(.link) }
        if values("\\[[ x]\\]", old) != values("\\[[ x]\\]", new) { result.insert(.checkbox) }
        return result
    }

    static func compare(old: String, new: String) -> [Change] {
        let a = blocks(old), b = blocks(new)
        let common = matches(a.map { $0.text }, b.map { $0.text }) + [(a.count, b.count)]
        var result: [Change] = []
        var i = 0, j = 0
        for (nextI, nextJ) in common {
            while i < nextI || j < nextJ {
                let before: Block? = i < nextI ? a[i] : nil
                let after: Block? = j < nextJ ? b[j] : nil
                let kind: Kind = before == nil ? .added : (after == nil ? .deleted : .modified)
                let (oldRanges, newRanges) = highlights(before?.text ?? "", after?.text ?? "")
                result.append(Change(kind: kind, old: before, new: after, oldHighlights: oldRanges,
                                     newHighlights: newRanges, filters: classify(before?.text ?? "", after?.text ?? "", kind: kind)))
                if before != nil { i += 1 }
                if after != nil { j += 1 }
            }
            i = nextI + 1; j = nextJ + 1
        }
        return result
    }
}
