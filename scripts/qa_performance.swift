import Foundation

struct BenchmarkResult {
    let name: String
    let elapsed: TimeInterval
    let detail: String
}

let markdownExtensions: Set<String> = [
    "md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "rmd", "qmd"
]
let editableTextExtensions = markdownExtensions.union(["txt"])
let fileManager = FileManager.default
let root = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("mde-qa-\(UUID().uuidString)", isDirectory: true)

func measure(_ name: String, _ block: () throws -> String) rethrows -> BenchmarkResult {
    let start = CFAbsoluteTimeGetCurrent()
    let detail = try block()
    return BenchmarkResult(name: name, elapsed: CFAbsoluteTimeGetCurrent() - start, detail: detail)
}

func writeFile(_ url: URL, repeatedLine: String, targetBytes: Int) throws {
    var output = ""
    output.reserveCapacity(targetBytes + repeatedLine.utf8.count)
    while output.utf8.count < targetBytes {
        output += repeatedLine
    }
    try output.write(to: url, atomically: true, encoding: .utf8)
}

func readEditableTextFile(at fileURL: URL) -> String {
    if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
        return content
    }

    var detectedEncoding = String.Encoding.utf8
    return (try? String(contentsOf: fileURL, usedEncoding: &detectedEncoding)) ?? ""
}

func writeContentWithBackup(_ content: String, to fileURL: URL) throws {
    let backupFileURL = fileURL
        .deletingLastPathComponent()
        .appendingPathComponent(".\(fileURL.lastPathComponent).mde-backup")
    let writeFileURL = fileURL
        .deletingLastPathComponent()
        .appendingPathComponent(".\(fileURL.lastPathComponent).mde-write-\(UUID().uuidString)")

    if fileManager.fileExists(atPath: backupFileURL.path) {
        try fileManager.removeItem(at: backupFileURL)
    }

    if fileManager.fileExists(atPath: fileURL.path) {
        try fileManager.copyItem(at: fileURL, to: backupFileURL)
    }

    try content.write(to: writeFileURL, atomically: true, encoding: .utf8)

    if fileManager.fileExists(atPath: fileURL.path) {
        _ = try fileManager.replaceItemAt(fileURL, withItemAt: writeFileURL)
    } else {
        try fileManager.moveItem(at: writeFileURL, to: fileURL)
    }
}

func shallowDirectoryLoad(at url: URL) -> Int {
    guard let contents = try? fileManager.contentsOfDirectory(
        at: url,
        includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey, .fileSizeKey],
        options: [.skipsHiddenFiles]
    ) else { return 0 }

    return contents.reduce(0) { count, url in
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        let isDirectory = values?.isDirectory ?? false
        if isDirectory || editableTextExtensions.contains(url.pathExtension.lowercased()) {
            return count + 1
        }
        return count
    }
}

func recursiveMarkdownIndex(at url: URL) -> Int {
    guard let enumerator = fileManager.enumerator(
        at: url,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants]
    ) else { return 0 }

    var count = 0
    for case let fileURL as URL in enumerator {
        guard editableTextExtensions.contains(fileURL.pathExtension.lowercased()) else { continue }
        let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
        if values?.isRegularFile == true {
            count += 1
        }
    }
    return count
}

func parseHeadings(from markdown: String) -> Int {
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
    var count = 0
    var isInsideCodeBlock = false

    for line in lines {
        let lineString = String(line)
        let trimmed = lineString.trimmingCharacters(in: .whitespaces)

        if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
            isInsideCodeBlock.toggle()
        } else if !isInsideCodeBlock {
            let hashes = line.prefix { $0 == "#" }
            let hashCount = hashes.count
            if hashCount >= 1,
               hashCount <= 6,
               line.dropFirst(hashCount).first?.isWhitespace == true {
                count += 1
            }
        }
    }

    return count
}

func setupFixture() throws -> (large1MB: URL, large5MB: URL, large20MB: URL) {
    try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

    for dirIndex in 0..<80 {
        let dirURL = root.appendingPathComponent("section-\(dirIndex)", isDirectory: true)
        try fileManager.createDirectory(at: dirURL, withIntermediateDirectories: true)
        for fileIndex in 0..<80 {
            let ext = fileIndex % 10 == 0 ? "txt" : "md"
            let fileURL = dirURL.appendingPathComponent("note-\(fileIndex).\(ext)")
            try "# Note \(dirIndex)-\(fileIndex)\n\n- item\n- item\n".write(to: fileURL, atomically: false, encoding: .utf8)
        }
    }

    let line = "# Heading\n\nThis is a QA markdown paragraph with **bold**, _italic_, [link](https://example.com), and `code`.\n\n"
    let large1MB = root.appendingPathComponent("large-1mb.md")
    let large5MB = root.appendingPathComponent("large-5mb.md")
    let large20MB = root.appendingPathComponent("large-20mb.md")
    try writeFile(large1MB, repeatedLine: line, targetBytes: 1_000_000)
    try writeFile(large5MB, repeatedLine: line, targetBytes: 5_000_000)
    try writeFile(large20MB, repeatedLine: line, targetBytes: 20_000_000)
    return (large1MB, large5MB, large20MB)
}

do {
    let files = try setupFixture()
    defer { try? fileManager.removeItem(at: root) }

    let results = try [
        measure("shallow-root-scan") {
            "\(shallowDirectoryLoad(at: root)) visible root entries"
        },
        measure("recursive-quick-open-index") {
            "\(recursiveMarkdownIndex(at: root)) editable files"
        },
        measure("read-1mb") {
            "\(readEditableTextFile(at: files.large1MB).utf8.count) bytes"
        },
        measure("read-5mb") {
            "\(readEditableTextFile(at: files.large5MB).utf8.count) bytes"
        },
        measure("read-20mb") {
            "\(readEditableTextFile(at: files.large20MB).utf8.count) bytes"
        },
        measure("outline-5mb") {
            "\(parseHeadings(from: readEditableTextFile(at: files.large5MB))) headings"
        },
        measure("outline-20mb") {
            "\(parseHeadings(from: readEditableTextFile(at: files.large20MB))) headings"
        },
        measure("save-5mb-with-backup") {
            let content = readEditableTextFile(at: files.large5MB)
            try writeContentWithBackup(content + "\n<!-- qa save -->\n", to: files.large5MB)
            return "\(try fileManager.attributesOfItem(atPath: files.large5MB.path)[.size] ?? 0) bytes"
        }
    ]

    print("mde QA performance fixture: \(root.path)")
    for result in results {
        print(String(format: "%-28@ %8.3fs  %@", result.name as NSString, result.elapsed, result.detail))
    }
} catch {
    fputs("QA performance failed: \(error)\n", stderr)
    exit(1)
}
