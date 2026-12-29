import Foundation

/// Renders the shared Markdown body for preview and export.
enum MarkdownHTMLRenderer {
    static func render(_ text: String) -> String {
        var html = ""
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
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
            // Export supported all six heading levels.
            if line.hasPrefix("###### ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h6>\(processInline(String(line.dropFirst(7))))</h6>\n"
                i += 1; continue
            }
            if line.hasPrefix("##### ") {
                if inList { html += "</\(listType)>\n"; inList = false }
                html += "<h5>\(processInline(String(line.dropFirst(6))))</h5>\n"
                i += 1; continue
            }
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

    private static func processInline(_ text: String) -> String {
        InlineMarkdown.render(text)
    }

    private static func renderTable(lines: [String], startIndex i: inout Int) -> String {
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

    private static func escapeHTML(_ text: String) -> String {
        InlineMarkdown.escapeHTML(text)
    }
}
