import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

@MainActor
enum ExportService {
    enum Format: String {
        case pdf
        case html

        var displayName: String {
            switch self {
            case .pdf: return "PDF"
            case .html: return "HTML"
            }
        }

        var fileExtension: String {
            rawValue
        }

        var contentType: UTType {
            switch self {
            case .pdf: return .pdf
            case .html: return .html
            }
        }
    }

    private struct RenderedPage {
        let renderer: HiddenRenderer
        let html: String
    }

    static func export(markdown: String, suggestedName: String = "Document", format: Format, theme: Theme, isDark: Bool) {
        guard let destinationURL = destinationURL(for: format, suggestedName: suggestedName) else { return }

        Task { @MainActor in
            do {
                switch format {
                case .pdf:
                    let pdfData = try await makePDF(markdown: markdown, theme: theme, isDark: isDark)
                    try pdfData.write(to: destinationURL, options: .atomic)
                case .html:
                    let html = try await makeStandaloneHTML(markdown: markdown, theme: theme, isDark: isDark)
                    try html.write(to: destinationURL, atomically: true, encoding: .utf8)
                }
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    private static func destinationURL(for format: Format, suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = "\(suggestedName).\(format.fileExtension)"
        panel.title = "Export as \(format.displayName)"
        panel.message = "Choose where to save the exported \(format.displayName.lowercased()) file."

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return url.pathExtension.lowercased() == format.fileExtension ? url : url.deletingPathExtension().appendingPathExtension(format.fileExtension)
    }

    private static func makeStandaloneHTML(markdown: String, theme: Theme, isDark: Bool) async throws -> String {
        let page = try await makeRenderedPage(markdown: markdown, theme: theme, isDark: isDark)
        return staticHTMLDocument(renderedHTML: page.html, theme: theme, isDark: isDark)
    }

    private static func makePDF(markdown: String, theme: Theme, isDark: Bool) async throws -> Data {
        let page = try await makeRenderedPage(markdown: markdown, theme: theme, isDark: isDark)
        let contentHeight: Double = try await page.renderer.evaluateJavaScript(
            "Math.max(document.body.scrollHeight, document.documentElement.scrollHeight, document.getElementById('editor').scrollHeight + 64)"
        )
        return try await page.renderer.createPDF(height: CGFloat(max(contentHeight, 900)))
    }

    private static func makeRenderedPage(markdown: String, theme: Theme, isDark: Bool) async throws -> RenderedPage {
        let renderer = HiddenRenderer(width: documentWidth(for: theme))
        try await renderer.loadHTMLString(renderShellHTML(theme: theme, isDark: isDark))
        let markdownJSON = try jsonStringLiteral(markdown)
        let html: String = try await renderer.evaluateJavaScript("renderForExport(\(markdownJSON))")
        return RenderedPage(renderer: renderer, html: html)
    }

    private static func documentWidth(for theme: Theme) -> CGFloat {
        CGFloat(max(theme.previewMaxWidth + 96, 720))
    }

    private static func staticHTMLDocument(renderedHTML: String, theme: Theme, isDark: Bool) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset=\"utf-8\">
            <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
            \(styleBlock(theme: theme, isDark: isDark))
        </head>
        <body>
            <div id=\"editor\">\(renderedHTML)</div>
        </body>
        </html>
        """
    }

    private static func renderShellHTML(theme: Theme, isDark: Bool) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset=\"utf-8\">
            <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
            \(styleBlock(theme: theme, isDark: isDark))
        </head>
        <body>
            <div id=\"editor\"></div>
            <script>
                const editor = document.getElementById('editor');
                \(markdownParserScript)
                function renderForExport(markdown) {
                    editor.innerHTML = parseMarkdown(markdown || '');
                    return editor.innerHTML;
                }
            </script>
        </body>
        </html>
        """
    }

    private static func styleBlock(theme: Theme, isDark: Bool) -> String {
        let background = isDark ? "#1e1e1e" : "#ffffff"
        let foreground = isDark ? "#e6e6e6" : "#2c2c2c"

        return """
        <style>
            :root {
                color-scheme: \(isDark ? "dark" : "light");
                --editor-accent: \(theme.accentColorHex);
                --editor-background: \(background);
                --editor-foreground: \(foreground);
                --editor-border: \(isDark ? "rgba(255,255,255,0.08)" : "rgba(0,0,0,0.08)");
                --editor-secondary: \(isDark ? "rgba(255,255,255,0.18)" : "rgba(0,0,0,0.12)");
                --editor-muted: \(isDark ? "rgba(230,230,230,0.7)" : "rgba(44,44,44,0.72)");
                --editor-code-bg: \(isDark ? "rgba(255,255,255,0.06)" : "rgba(0,0,0,0.045)");
                --editor-quote-border: \(isDark ? "rgba(255,255,255,0.18)" : "rgba(0,0,0,0.16)");
                --editor-selection: color-mix(in srgb, \(theme.accentColorHex) 20%, transparent);
            }
            * { box-sizing: border-box; }
            html, body {
                margin: 0;
                padding: 0;
                background: var(--editor-background);
                color: var(--editor-foreground);
                font-family: -apple-system, BlinkMacSystemFont, \"SF Pro Text\", sans-serif;
            }
            body {
                padding: 32px;
            }
            #editor {
                width: min(100%, \(theme.previewMaxWidth)px);
                margin: 0 auto;
                padding: 32px 36px 48px;
                outline: none;
                font-size: 16px;
                line-height: 1.65;
                color: var(--editor-foreground);
                caret-color: var(--editor-accent);
            }
            ::selection {
                background: var(--editor-selection);
            }
            h1, h2, h3, h4, h5, h6 {
                line-height: 1.2;
                margin: 1.5em 0 0.6em;
                font-weight: 700;
            }
            h1 { font-size: 2.2em; }
            h2 { font-size: 1.7em; }
            h3 { font-size: 1.35em; }
            h4 { font-size: 1.15em; }
            p {
                margin: 0 0 1em;
            }
            blockquote {
                margin: 1.2em 0;
                padding-left: 1em;
                border-left: 4px solid var(--editor-quote-border);
                color: var(--editor-muted);
            }
            code {
                font-family: ui-monospace, \"SF Mono\", SFMono-Regular, Menlo, Consolas, monospace;
                background: var(--editor-code-bg);
                padding: 0.15em 0.4em;
                border-radius: 6px;
                font-size: 0.92em;
            }
            pre {
                background: var(--editor-code-bg);
                padding: 1em 1.1em;
                border-radius: 10px;
                overflow-x: auto;
                margin: 1.2em 0;
            }
            pre code {
                background: transparent;
                padding: 0;
            }
            a {
                color: var(--editor-accent);
                text-decoration: none;
            }
            a:hover {
                text-decoration: underline;
            }
            ul, ol {
                margin: 0 0 1em 1.4em;
            }
            li {
                margin: 0.35em 0;
            }
            hr {
                border: none;
                border-top: 1px solid var(--editor-border);
                margin: 1.8em 0;
            }
            table {
                border-collapse: collapse;
                width: 100%;
                margin: 1.2em 0;
            }
            th, td {
                border: 1px solid var(--editor-border);
                padding: 0.55em 0.75em;
                text-align: left;
            }
            th {
                background: var(--editor-code-bg);
            }
            img {
                max-width: 100%;
                border-radius: 10px;
            }
            .task-list-item {
                list-style: none;
                margin-left: -1.2em;
            }
            .task-list-item input {
                margin-right: 0.55em;
            }
        </style>
        """
    }

    private static let markdownParserScript = #"""
        const escapeHtml = (str) => String(str)
            .replace(/&/g, '&amp;')
            .replace(/</g, '&lt;')
            .replace(/>/g, '&gt;')
            .replace(/\"/g, '&quot;')
            .replace(/'/g, '&#39;');

        function applyInlineFormatting(text) {
            let html = escapeHtml(text);
            
            // Support <br> and <br /> (case-insensitive)
            html = html.replace(/&lt;br\s*\/?&gt;/gi, '<br>');

            html = html.replace(/`([^`]+)`/g, '<code>$1</code>');
            html = html.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
            html = html.replace(/__([^_]+)__/g, '<strong>$1</strong>');
            html = html.replace(/\*([^*]+)\*/g, '<em>$1</em>');
            html = html.replace(/_([^_]+)_/g, '<em>$1</em>');
            html = html.replace(/~~([^~]+)~~/g, '<del>$1</del>');
            html = html.replace(/\[([^\]]+)\]\(([^)]+)\)/g, '<a href="$2">$1</a>');
            return html;
        }

        function parseMarkdown(markdown) {
            if (!markdown) return '';

            const lines = markdown.replace(/\r\n/g, '\n').split('\n');
            let html = '';
            let inCodeBlock = false;
            let codeBuffer = [];
            let listStack = [];
            let blockquoteBuffer = [];
            let paragraphBuffer = [];
            let tableBuffer = [];

            const closeParagraph = () => {
                if (paragraphBuffer.length) {
                    html += `<p>${applyInlineFormatting(paragraphBuffer.join(' '))}</p>`;
                    paragraphBuffer = [];
                }
            };

            const closeLists = (level = 0) => {
                while (listStack.length > level) {
                    html += `</${listStack.pop()}>`;
                }
            };

            const closeBlockquote = () => {
                if (blockquoteBuffer.length) {
                    html += `<blockquote>${parseMarkdown(blockquoteBuffer.join('\n'))}</blockquote>`;
                    blockquoteBuffer = [];
                }
            };

            const flushTable = () => {
                if (!tableBuffer.length) return;
                const rows = tableBuffer.map(line => line.split('|').slice(1, -1).map(cell => cell.trim()));
                if (rows.length >= 2 && rows[1].every(cell => /^:?-{3,}:?$/.test(cell))) {
                    const header = rows[0].map(cell => `<th>${applyInlineFormatting(cell)}</th>`).join('');
                    const bodyRows = rows.slice(2).map(row => `<tr>${row.map(cell => `<td>${applyInlineFormatting(cell)}</td>`).join('')}</tr>`).join('');
                    html += `<table><thead><tr>${header}</tr></thead><tbody>${bodyRows}</tbody></table>`;
                } else {
                    for (const line of tableBuffer) paragraphBuffer.push(line);
                }
                tableBuffer = [];
            };

            for (let i = 0; i < lines.length; i += 1) {
                const line = lines[i];

                if (/^```/.test(line.trim())) {
                    flushTable();
                    closeParagraph();
                    closeBlockquote();
                    closeLists();
                    if (inCodeBlock) {
                        html += `<pre><code>${escapeHtml(codeBuffer.join('\n'))}</code></pre>`;
                        codeBuffer = [];
                    }
                    inCodeBlock = !inCodeBlock;
                    continue;
                }

                if (inCodeBlock) {
                    codeBuffer.push(line);
                    continue;
                }

                if (/^\|.*\|$/.test(line.trim())) {
                    closeParagraph();
                    closeBlockquote();
                    closeLists();
                    tableBuffer.push(line.trim());
                    continue;
                } else {
                    flushTable();
                }

                if (!line.trim()) {
                    closeParagraph();
                    closeBlockquote();
                    closeLists();
                    continue;
                }

                const headingMatch = line.match(/^(#{1,6})\s+(.*)$/);
                if (headingMatch) {
                    closeParagraph();
                    closeBlockquote();
                    closeLists();
                    const level = headingMatch[1].length;
                    html += `<h${level}>${applyInlineFormatting(headingMatch[2].trim())}</h${level}>`;
                    continue;
                }

                const hrMatch = line.trim().match(/^([-*_])(?:\s*\1){2,}$/);
                if (hrMatch) {
                    closeParagraph();
                    closeBlockquote();
                    closeLists();
                    html += '<hr>';
                    continue;
                }

                if (/^>\s?/.test(line)) {
                    closeParagraph();
                    closeLists();
                    blockquoteBuffer.push(line.replace(/^>\s?/, ''));
                    continue;
                } else {
                    closeBlockquote();
                }

                const listMatch = line.match(/^(\s*)([-*+] |\d+\. )(.*)$/);
                if (listMatch) {
                    closeParagraph();
                    closeBlockquote();
                    const indent = Math.floor(listMatch[1].length / 2);
                    const marker = listMatch[2];
                    const itemText = listMatch[3];
                    const listType = /\d/.test(marker) ? 'ol' : 'ul';
                    while (listStack.length < indent + 1) {
                        listStack.push(listType);
                        html += `<${listType}>`;
                    }
                    while (listStack.length > indent + 1) {
                        html += `</${listStack.pop()}>`;
                    }
                    if (listStack[listStack.length - 1] !== listType) {
                        html += `</${listStack.pop()}>`;
                        listStack.push(listType);
                        html += `<${listType}>`;
                    }
                    const taskMatch = itemText.match(/^\[( |x|X)\]\s+(.*)$/);
                    if (taskMatch) {
                        const checked = /x/i.test(taskMatch[1]);
                        html += `<li class="task-list-item"><input type="checkbox" ${checked ? 'checked' : ''} disabled> ${applyInlineFormatting(taskMatch[2])}</li>`;
                    } else {
                        html += `<li>${applyInlineFormatting(itemText)}</li>`;
                    }
                    continue;
                }

                paragraphBuffer.push(line.trim());
            }

            flushTable();
            closeParagraph();
            closeBlockquote();
            closeLists();
            if (inCodeBlock) {
                html += `<pre><code>${escapeHtml(codeBuffer.join('\n'))}</code></pre>`;
            }
            return html;
        }
    """#

    private static func jsonStringLiteral(_ string: String) throws -> String {
        let data = try JSONEncoder().encode(string)
        guard let encoded = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return encoded
    }
}

@MainActor
private final class HiddenRenderer: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private var loadContinuation: CheckedContinuation<Void, Error>?

    init(width: CGFloat) {
        let configuration = WKWebViewConfiguration()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: 1200), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
    }

    func loadHTMLString(_ html: String) async throws {
        try await withCheckedThrowingContinuation { continuation in
            loadContinuation = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func evaluateJavaScript<T>(_ script: String) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let value = result as? T else {
                    continuation.resume(throwing: CocoaError(.coderInvalidValue))
                    return
                }
                continuation.resume(returning: value)
            }
        }
    }

    func createPDF(height: CGFloat) async throws -> Data {
        let configuration = WKPDFConfiguration()
        configuration.rect = CGRect(x: 0, y: 0, width: webView.bounds.width, height: height)

        return try await withCheckedThrowingContinuation { continuation in
            webView.createPDF(configuration: configuration) { result in
                switch result {
                case .success(let data):
                    continuation.resume(returning: data)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }
}
