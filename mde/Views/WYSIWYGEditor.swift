import SwiftUI
import WebKit

/// WKWebView-based WYSIWYG markdown editor (Typora-style)
/// - Renders markdown as full HTML (tables, math, images, etc.)
/// - contentEditable allows inline editing
/// - Changes convert back to markdown automatically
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

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "contentChanged")
        contentController.add(context.coordinator, name: "ready")
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.pageZoom = zoomLevel

        // Transparent WKWebView — HTML CSS handles all background colors
        webView.setValue(false, forKey: "drawsBackground")
        // Set underpage color for overscroll/rubber-banding area
        let bgColor = isDark ? NSColor(red: 0.118, green: 0.118, blue: 0.118, alpha: 1) : NSColor.white
        webView.underPageBackgroundColor = bgColor

        let html = generateEditorHTML()
        webView.loadHTMLString(html, baseURL: baseURL)

        context.coordinator.webView = webView
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        var shouldRefreshFind = false

        if webView.pageZoom != zoomLevel {
            webView.pageZoom = zoomLevel
        }

        if coordinator.lastBaseURL?.path != baseURL?.path {
            coordinator.lastBaseURL = baseURL
            coordinator.isReady = false
            let html = generateEditorHTML()
            webView.loadHTMLString(html, baseURL: baseURL)
            return
        }

        // Update content if changed externally
        if coordinator.isReady && markdown != coordinator.lastSentMarkdown {
            coordinator.lastSentMarkdown = markdown
            if let jsonData = try? JSONEncoder().encode(markdown),
               let jsonString = String(data: jsonData, encoding: .utf8) {
                webView.evaluateJavaScript("setMarkdown(\(jsonString))")
                shouldRefreshFind = true
            }
        }

        // Update theme
        let darkChanged = coordinator.lastDark != isDark
        if darkChanged {
            coordinator.lastDark = isDark
            webView.evaluateJavaScript("setTheme(\(isDark))")
            let bgColor = isDark ? NSColor(red: 0.118, green: 0.118, blue: 0.118, alpha: 1) : NSColor.white
            webView.underPageBackgroundColor = bgColor
        }

        if coordinator.lastFocusMode != focusMode {
            coordinator.lastFocusMode = focusMode
            webView.evaluateJavaScript("setFocusMode(\(focusMode))")
        }

        // Handle formatting action
        if let action = formattingAction {
            let cmd = formattingCommand(for: action)
            webView.evaluateJavaScript(cmd)
            shouldRefreshFind = true
            DispatchQueue.main.async {
                self.formattingAction = nil
            }
        }

        coordinator.syncFindState(in: webView, forceRefresh: shouldRefreshFind)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "contentChanged")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "ready")
    }

    private func formattingCommand(for action: MarkdownFormatting) -> String {
        switch action {
        case .bold: return "applyFormat('bold')"
        case .italic: return "applyFormat('italic')"
        case .strikethrough: return "applyFormat('strikethrough')"
        case .heading1: return "applyFormat('h1')"
        case .heading2: return "applyFormat('h2')"
        case .heading3: return "applyFormat('h3')"
        case .codeInline: return "applyFormat('code')"
        case .codeBlock: return "applyFormat('codeblock')"
        case .bulletList: return "applyFormat('ul')"
        case .numberedList: return "applyFormat('ol')"
        case .taskList: return "applyFormat('tasklist')"
        case .link: return "applyFormat('link')"
        case .image: return "applyFormat('image')"
        case .blockquote: return "applyFormat('blockquote')"
        case .horizontalRule: return "applyFormat('hr')"
        case .table: return "applyFormat('table')"
        }
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: WYSIWYGEditor
        weak var webView: WKWebView?
        var isReady = false
        var lastSentMarkdown = ""
        var lastDark = false
        var lastFocusMode = false
        var lastBaseURL: URL?
        private var isReceivingUpdate = false
        private var flushObserver: Any?
        private var lastFindQuery = ""
        private var lastFindCaseSensitive = false
        private var lastFindPresented = false
        private var lastHandledFindActionID: UUID?

        init(_ parent: WYSIWYGEditor) {
            self.parent = parent
            self.lastDark = parent.isDark
            self.lastFocusMode = parent.focusMode
            self.lastBaseURL = parent.baseURL
            super.init()
            // Listen for flush requests (triggered before save)
            flushObserver = NotificationCenter.default.addObserver(
                forName: .mdeFlushContent, object: nil, queue: .main
            ) { [weak self] _ in
                self?.flushContent()
            }
        }

        deinit {
            if let obs = flushObserver {
                NotificationCenter.default.removeObserver(obs)
            }
        }

        /// Immediately fetch current markdown from WebView and update binding
        func flushContent() {
            guard isReady, let webView = webView else { return }
            webView.evaluateJavaScript("getMarkdown()") { [weak self] result, _ in
                guard let self = self, let md = result as? String else { return }
                self.lastSentMarkdown = md
                DispatchQueue.main.async {
                    self.parent.markdown = md
                    if self.parent.isFindPresented {
                        self.syncFindState(in: webView, forceRefresh: true)
                    }
                }
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "ready" {
                isReady = true
                lastSentMarkdown = parent.markdown
                if let jsonData = try? JSONEncoder().encode(parent.markdown),
                   let jsonString = String(data: jsonData, encoding: .utf8) {
                    webView?.evaluateJavaScript("setMarkdown(\(jsonString))")
                }
                webView?.evaluateJavaScript("setTheme(\(parent.isDark))")
                webView?.evaluateJavaScript("setFocusMode(\(parent.focusMode))")
                if let webView, parent.isFindPresented {
                    syncFindState(in: webView, forceRefresh: true)
                }
            } else if message.name == "contentChanged" {
                guard let md = message.body as? String else { return }
                isReceivingUpdate = true
                lastSentMarkdown = md
                DispatchQueue.main.async {
                    self.parent.markdown = md
                    self.isReceivingUpdate = false
                    if let webView = self.webView, self.parent.isFindPresented {
                        self.syncFindState(in: webView, forceRefresh: true)
                    }
                }
            }
        }

        func syncFindState(in webView: WKWebView, forceRefresh: Bool) {
            let shouldRefresh = forceRefresh ||
                lastFindPresented != parent.isFindPresented ||
                lastFindQuery != parent.findQuery ||
                lastFindCaseSensitive != parent.isFindCaseSensitive

            if shouldRefresh {
                webView.evaluateJavaScript(findScript(named: "updateFindHighlights")) { [weak self] result, _ in
                    self?.handleFindResult(result)
                }
                lastFindPresented = parent.isFindPresented
                lastFindQuery = parent.findQuery
                lastFindCaseSensitive = parent.isFindCaseSensitive
            }

            guard let request = parent.findActionRequest,
                  request.id != lastHandledFindActionID,
                  parent.isFindPresented else { return }

            let command: String
            switch request.action {
            case .findNext:
                command = "findNextMatch()"
            case .findPrevious:
                command = "findPreviousMatch()"
            case .replaceCurrent:
                command = "replaceCurrentMatch(\(quoted(parent.replaceText)))"
            case .replaceAll:
                command = "replaceAllMatches(\(quoted(parent.replaceText)))"
            }

            webView.evaluateJavaScript(command) { [weak self] result, _ in
                self?.handleFindResult(result)
            }
            lastHandledFindActionID = request.id
        }

        private func findScript(named name: String) -> String {
            "\(name)(\(parent.isFindPresented), \(quoted(parent.findQuery)), \(parent.isFindCaseSensitive))"
        }

        private func quoted(_ value: String) -> String {
            if let data = try? JSONEncoder().encode(value),
               let string = String(data: data, encoding: .utf8) {
                return string
            }
            return "\"\""
        }

        private func handleFindResult(_ result: Any?) {
            guard let dict = result as? [String: Any] else {
                parent.onFindResult(0, 0)
                return
            }
            let count = (dict["count"] as? NSNumber)?.intValue ?? 0
            let current = (dict["current"] as? NSNumber)?.intValue ?? 0
            parent.onFindResult(count, current)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {}
    }

    // MARK: - HTML Generation

    private func generateEditorHTML() -> String {
        return """
        <!DOCTYPE html>
        <html class="\(isDark ? "dark" : "")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root {
            --bg: #ffffff;
            --fg: #1e1e1e;
            --code-bg: #f5f5f5;
            --border: #e0e0e0;
            --link: \(theme.accentColorHex);
            --blockquote-border: #ddd;
            --blockquote-bg: rgba(0,0,0,0.03);
            --table-header-bg: #f0f0f0;
            --selection: \(theme.accentColorHex)22;
        }
        .dark, .dark:root {
            --bg: #1e1e1e;
            --fg: #d4d4d4;
            --code-bg: #2d2d2d;
            --border: #404040;
            --blockquote-border: #555;
            --blockquote-bg: rgba(255,255,255,0.04);
            --table-header-bg: #2a2a2a;
            --selection: \(theme.accentColorHex)33;
        }
        * { box-sizing: border-box; margin: 0; padding: 0; }
        html {
            min-height: 100%;
            background: var(--bg);
            color: var(--fg);
        }
        body {
            min-height: 100%;
            background: var(--bg);
            color: var(--fg);
        }
        #editor {
            font-family: '\(theme.previewFontName)', -apple-system, sans-serif;
            font-size: \(theme.previewFontSize)px;
            line-height: 1.75;
            padding: 32px 48px;
            max-width: \(Int(theme.previewMaxWidth))px;
            margin: 0 auto;
            min-height: 100vh;
            outline: none;
            word-wrap: break-word;
            overflow-wrap: break-word;
        }
        #editor:focus { outline: none; }
        #editor ::selection { background: var(--selection); }

        /* Typography */
        h1, h2, h3, h4, h5, h6 {
            margin-top: 1.4em; margin-bottom: 0.4em; font-weight: 600; line-height: 1.3;
        }
        h1 { font-size: 2em; border-bottom: 1px solid var(--border); padding-bottom: 0.3em; }
        h2 { font-size: 1.5em; border-bottom: 1px solid var(--border); padding-bottom: 0.25em; }
        h3 { font-size: 1.25em; }
        h4 { font-size: 1.1em; }
        p { margin: 0.7em 0; }
        a { color: var(--link); text-decoration: none; }
        a:hover { text-decoration: underline; }

        /* Code */
        code {
            font-family: '\(theme.previewCodeFontName)', 'SF Mono', Menlo, monospace;
            font-size: \(theme.previewCodeFontSize)px;
            background: var(--code-bg);
            padding: 2px 6px;
            border-radius: 4px;
        }
        pre {
            background: var(--code-bg);
            padding: 16px 20px;
            border-radius: 8px;
            overflow-x: auto;
            margin: 1em 0;
        }
        pre code { background: none; padding: 0; font-size: \(theme.previewCodeFontSize)px; }

        /* Blockquote */
        blockquote {
            border-left: 4px solid var(--blockquote-border);
            margin: 1em 0;
            padding: 0.5em 1.2em;
            color: color-mix(in srgb, var(--fg) 70%, transparent);
            background: var(--blockquote-bg);
            border-radius: 4px;
        }

        /* Tables */
        table {
            border-collapse: collapse;
            width: 100%;
            margin: 1em 0;
            font-size: 0.95em;
        }
        th, td {
            border: 1px solid var(--border);
            padding: 10px 14px;
            text-align: left;
        }
        th {
            background: var(--table-header-bg);
            font-weight: 600;
        }
        tr:hover td { background: var(--selection); }

        /* Lists */
        ul, ol { padding-left: 1.6em; margin: 0.6em 0; }
        li { margin: 0.3em 0; }
        li > ul, li > ol { margin: 0.2em 0; }
        input[type="checkbox"] {
            margin-right: 8px;
            transform: scale(1.1);
            cursor: pointer;
        }

        /* Horizontal Rule */
        hr {
            border: none;
            border-top: 1px solid var(--border);
            margin: 2em 0;
        }

        /* Images */
        img {
            max-width: 100%;
            border-radius: 6px;
            margin: 0.8em 0;
        }

        /* Strikethrough */
        del { opacity: 0.6; }

        .mde-find-match {
            background: rgba(255, 215, 0, 0.35);
            border-radius: 3px;
        }
        .mde-find-match.current {
            background: rgba(255, 149, 0, 0.55);
        }

        /* Task list */
        ul.task-list { list-style: none; padding-left: 0.5em; }
        ul.task-list li { display: flex; align-items: baseline; gap: 4px; }

        /* Empty state */
        #editor:empty:before {
            content: 'Start writing...';
            color: color-mix(in srgb, var(--fg) 30%, transparent);
            pointer-events: none;
        }

        .focus-mode .focus-dim {
            opacity: 0.3;
            transition: opacity 0.15s ease;
        }
        .focus-mode .focus-active {
            opacity: 1;
        }
        </style>
        </head>
        <body class="\(isDark ? "dark" : "")">
        <div id="editor" contenteditable="true" spellcheck="true"></div>

        <script>
        // ===== Markdown Parser =====
        function parseMarkdown(md) {
            if (!md) return '<p><br></p>';
            let html = '';
            const lines = md.split('\\n');
            let i = 0;

            while (i < lines.length) {
                const line = lines[i];

                // Code block
                if (line.startsWith('```')) {
                    const lang = line.slice(3).trim();
                    let code = '';
                    i++;
                    while (i < lines.length && !lines[i].startsWith('```')) {
                        code += escapeHtml(lines[i]) + '\\n';
                        i++;
                    }
                    if (i < lines.length) i++; // skip closing ```
                    html += `<pre><code class="language-${lang}">${code.trimEnd()}</code></pre>\\n`;
                    continue;
                }

                // Table
                if (line.includes('|') && line.trim().startsWith('|') && i + 1 < lines.length && /^\\|[\\s\\-:|]+\\|$/.test(lines[i+1])) {
                    html += renderTable(lines, i);
                    while (i < lines.length && lines[i].includes('|') && lines[i].trim().startsWith('|')) { i++; }
                    continue;
                }

                // Heading
                const headingMatch = line.match(/^(#{1,6})\\s+(.+)$/);
                if (headingMatch) {
                    const level = headingMatch[1].length;
                    html += `<h${level}>${parseInline(headingMatch[2])}</h${level}>\\n`;
                    i++;
                    continue;
                }

                // Horizontal rule
                if (/^(---|\\*\\*\\*|___)\\s*$/.test(line.trim())) {
                    html += '<hr>\\n';
                    i++;
                    continue;
                }

                // Blockquote (supports empty > lines within block)
                if (line.startsWith('>')) {
                    let bqContent = '';
                    while (i < lines.length && (lines[i].startsWith('> ') || lines[i] === '>')) {
                        bqContent += (lines[i].startsWith('> ') ? lines[i].slice(2) : lines[i].slice(1)) + '\\n';
                        i++;
                    }
                    html += `<blockquote>${parseMarkdown(bqContent.trimEnd())}</blockquote>\\n`;
                    continue;
                }

                // Task list
                if (/^- \\[([ xX])\\]/.test(line)) {
                    html += '<ul class="task-list">\\n';
                    while (i < lines.length && /^- \\[([ xX])\\]/.test(lines[i])) {
                        const checked = lines[i][3] === 'x' || lines[i][3] === 'X';
                        const text = lines[i].slice(6);
                        html += `<li><input type="checkbox" ${checked ? 'checked' : ''} onclick="toggleCheckbox(this)">${parseInline(text)}</li>\\n`;
                        i++;
                    }
                    html += '</ul>\\n';
                    continue;
                }

                // Unordered list
                if (/^[\\-\\*\\+]\\s+/.test(line)) {
                    html += '<ul>\\n';
                    while (i < lines.length && /^[\\-\\*\\+]\\s+/.test(lines[i])) {
                        const text = lines[i].replace(/^[\\-\\*\\+]\\s+/, '');
                        html += `<li>${parseInline(text)}</li>\\n`;
                        i++;
                    }
                    html += '</ul>\\n';
                    continue;
                }

                // Ordered list
                if (/^\\d+\\.\\s+/.test(line)) {
                    html += '<ol>\\n';
                    while (i < lines.length && /^\\d+\\.\\s+/.test(lines[i])) {
                        const text = lines[i].replace(/^\\d+\\.\\s+/, '');
                        html += `<li>${parseInline(text)}</li>\\n`;
                        i++;
                    }
                    html += '</ol>\\n';
                    continue;
                }

                // Empty line — use a single line break div for spacing
                if (line.trim() === '') {
                    html += '<p><br></p>\\n';
                    i++;
                    continue;
                }

                // Paragraph
                html += `<p>${parseInline(line)}</p>\\n`;
                i++;
            }

            return html;
        }

        function parseInline(text) {
            // Images
            text = text.replace(/!\\[([^\\]]*)\\]\\(([^)]+)\\)/g, '<img src="$2" alt="$1">');
            // Links
            text = text.replace(/\\[([^\\]]+)\\]\\(([^)]+)\\)/g, '<a href="$2">$1</a>');
            // Bold + Italic
            text = text.replace(/\\*\\*\\*(.+?)\\*\\*\\*/g, '<strong><em>$1</em></strong>');
            // Bold
            text = text.replace(/\\*\\*(.+?)\\*\\*/g, '<strong>$1</strong>');
            text = text.replace(/__(.+?)__/g, '<strong>$1</strong>');
            // Italic
            text = text.replace(/(?<!\\*)\\*([^*]+?)\\*(?!\\*)/g, '<em>$1</em>');
            text = text.replace(/(?<!_)_([^_]+?)_(?!_)/g, '<em>$1</em>');
            // Strikethrough
            text = text.replace(/~~(.+?)~~/g, '<del>$1</del>');
            // Inline code
            text = text.replace(/`([^`]+)`/g, '<code>$1</code>');
            return text;
        }

        function renderTable(lines, startIdx) {
            let html = '<table>\\n<thead><tr>\\n';
            const headers = lines[startIdx].split('|').filter(c => c.trim() !== '');
            headers.forEach(h => { html += `<th>${parseInline(h.trim())}</th>\\n`; });
            html += '</tr></thead>\\n<tbody>\\n';

            let i = startIdx + 2; // skip header + separator
            while (i < lines.length && lines[i].includes('|') && lines[i].trim().startsWith('|')) {
                const cells = lines[i].split('|').filter(c => c.trim() !== '');
                html += '<tr>\\n';
                cells.forEach(c => { html += `<td>${parseInline(c.trim())}</td>\\n`; });
                html += '</tr>\\n';
                i++;
            }
            html += '</tbody></table>\\n';
            return html;
        }

        function escapeHtml(text) {
            return text.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
        }

        // ===== HTML to Markdown converter =====
        function htmlToMarkdown(el) {
            let md = '';
            const children = el.childNodes;

            for (let node of children) {
                if (node.nodeType === 3) { // text
                    md += node.textContent;
                    continue;
                }
                if (node.nodeType !== 1) continue;

                const tag = node.tagName.toLowerCase();

                switch (tag) {
                    case 'h1': md += '# ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'h2': md += '## ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'h3': md += '### ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'h4': md += '#### ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'h5': md += '##### ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'h6': md += '###### ' + getInlineMd(node) + '\\n\\n'; break;
                    case 'p':
                        const text = getInlineMd(node);
                        md += text + '\\n\\n';
                        break;
                    case 'blockquote':
                        const bqMd = htmlToMarkdown(node).trim().split('\\n').map(l => '> ' + l).join('\\n');
                        md += bqMd + '\\n\\n';
                        break;
                    case 'ul':
                        const isTask = node.classList.contains('task-list');
                        for (let li of node.children) {
                            if (isTask) {
                                const cb = li.querySelector('input[type="checkbox"]');
                                const checked = cb ? cb.checked : false;
                                const liText = getInlineMd(li).replace(/^\\s*/, '');
                                md += `- [${checked ? 'x' : ' '}] ${liText}\\n`;
                            } else {
                                md += '- ' + getInlineMd(li) + '\\n';
                            }
                        }
                        md += '\\n';
                        break;
                    case 'ol':
                        let num = 1;
                        for (let li of node.children) {
                            md += `${num}. ` + getInlineMd(li) + '\\n';
                            num++;
                        }
                        md += '\\n';
                        break;
                    case 'pre':
                        const codeEl = node.querySelector('code');
                        const lang = codeEl ? (codeEl.className.replace('language-', '') || '') : '';
                        const code = codeEl ? codeEl.textContent : node.textContent;
                        md += '```' + lang + '\\n' + code + '\\n```\\n\\n';
                        break;
                    case 'hr':
                        md += '---\\n\\n';
                        break;
                    case 'table':
                        md += tableToMarkdown(node) + '\\n';
                        break;
                    case 'br':
                        md += '\\n';
                        break;
                    case 'div':
                        md += htmlToMarkdown(node) + '\\n';
                        break;
                    default:
                        md += getInlineMd(node);
                }
            }
            return md;
        }

        function getInlineMd(el) {
            let result = '';
            for (let node of el.childNodes) {
                if (node.nodeType === 3) {
                    result += node.textContent;
                    continue;
                }
                if (node.nodeType !== 1) continue;
                const tag = node.tagName.toLowerCase();
                const inner = getInlineMd(node);

                switch (tag) {
                    case 'strong': case 'b': result += `**${inner}**`; break;
                    case 'em': case 'i': result += `_${inner}_`; break;
                    case 'del': case 's': result += `~~${inner}~~`; break;
                    case 'code': result += '`' + node.textContent + '`'; break;
                    case 'a': result += `[${inner}](${node.getAttribute('href') || ''})`; break;
                    case 'img': result += `![${node.alt || ''}](${node.getAttribute('src') || ''})`; break;
                    case 'br': result += '\\n'; break;
                    case 'input':
                        // Skip checkboxes (handled by parent)
                        break;
                    default: result += inner;
                }
            }
            return result;
        }

        function tableToMarkdown(table) {
            let md = '';
            const thead = table.querySelector('thead');
            const tbody = table.querySelector('tbody');

            if (thead) {
                const ths = thead.querySelectorAll('th');
                const headers = Array.from(ths).map(th => getInlineMd(th));
                md += '| ' + headers.join(' | ') + ' |\\n';
                md += '| ' + headers.map(() => '---').join(' | ') + ' |\\n';
            }

            if (tbody) {
                const rows = tbody.querySelectorAll('tr');
                for (let row of rows) {
                    const cells = row.querySelectorAll('td');
                    const cellTexts = Array.from(cells).map(td => getInlineMd(td));
                    md += '| ' + cellTexts.join(' | ') + ' |\\n';
                }
            }
            return md;
        }

        // ===== Editor Logic =====
        const editor = document.getElementById('editor');
        const focusSelector = 'p, h1, h2, h3, h4, h5, h6, blockquote, pre, ul, ol, table';
        let debounceTimer = null;
        let isSettingContent = false;
        let focusModeEnabled = false;
        const findState = { query: '', caseSensitive: false };

        function clearFocusClasses() {
            editor.querySelectorAll('.focus-dim, .focus-active').forEach(node => {
                node.classList.remove('focus-dim', 'focus-active');
            });
        }

        function closestFocusBlock(node) {
            while (node && node !== editor) {
                if (node.nodeType === 1 && node.matches(focusSelector)) return node;
                node = node.parentNode;
            }
            return null;
        }

        function updateFocusMode() {
            clearFocusClasses();
            if (!focusModeEnabled) return;

            const blocks = Array.from(editor.querySelectorAll(focusSelector));
            if (!blocks.length) return;

            const sel = window.getSelection();
            let activeBlock = sel && sel.rangeCount ? closestFocusBlock(sel.anchorNode) : null;
            if (!activeBlock) activeBlock = blocks[0];

            blocks.forEach(block => {
                block.classList.add(block === activeBlock ? 'focus-active' : 'focus-dim');
            });
        }

        function setMarkdown(md) {
            isSettingContent = true;
            const sel = saveSelection();
            editor.innerHTML = parseMarkdown(md);
            restoreSelection(sel);
            updateFocusMode();
            setTimeout(() => { isSettingContent = false; }, 50);
        }

        function setTheme(isDark) {
            const cls = isDark ? 'dark' : '';
            document.documentElement.className = cls;
            document.body.className = cls;
            document.body.classList.toggle('focus-mode', focusModeEnabled);
        }

        function setFocusMode(enabled) {
            focusModeEnabled = enabled;
            document.body.classList.toggle('focus-mode', enabled);
            updateFocusMode();
        }

        function getMarkdown() {
            return htmlToMarkdown(editor).replace(/\\n{3,}/g, '\\n\\n').trim();
        }

        // Formatting
        function applyFormat(type) {
            const sel = window.getSelection();
            if (!sel.rangeCount) return;

            switch (type) {
                case 'bold': document.execCommand('bold'); break;
                case 'italic': document.execCommand('italic'); break;
                case 'strikethrough': document.execCommand('strikeThrough'); break;
                case 'h1': wrapBlock('h1'); break;
                case 'h2': wrapBlock('h2'); break;
                case 'h3': wrapBlock('h3'); break;
                case 'code':
                    const range = sel.getRangeAt(0);
                    const code = document.createElement('code');
                    range.surroundContents(code);
                    break;
                case 'codeblock':
                    insertAtCursor('<pre><code>code here</code></pre>');
                    break;
                case 'ul': document.execCommand('insertUnorderedList'); break;
                case 'ol': document.execCommand('insertOrderedList'); break;
                case 'tasklist':
                    insertAtCursor('<ul class="task-list"><li><input type="checkbox" onclick="toggleCheckbox(this)"> task</li></ul>');
                    break;
                case 'link':
                    const url = 'url';
                    document.execCommand('createLink', false, url);
                    break;
                case 'image':
                    insertAtCursor('<img src="url" alt="image">');
                    break;
                case 'blockquote':
                    wrapBlock('blockquote');
                    break;
                case 'hr':
                    insertAtCursor('<hr>');
                    break;
                case 'table':
                    insertAtCursor('<table><thead><tr><th>Header 1</th><th>Header 2</th></tr></thead><tbody><tr><td>Cell 1</td><td>Cell 2</td></tr></tbody></table>');
                    break;
            }
            notifyChange();
        }

        function wrapBlock(tag) {
            const sel = window.getSelection();
            if (!sel.rangeCount) return;
            const range = sel.getRangeAt(0);
            let block = range.startContainer;
            while (block && block !== editor && block.parentNode !== editor) {
                block = block.parentNode;
            }
            if (block && block !== editor) {
                const newEl = document.createElement(tag);
                newEl.innerHTML = block.innerHTML || block.textContent;
                block.replaceWith(newEl);
                // Place cursor in new element
                const newRange = document.createRange();
                newRange.selectNodeContents(newEl);
                newRange.collapse(false);
                sel.removeAllRanges();
                sel.addRange(newRange);
            }
        }

        function insertAtCursor(html) {
            const sel = window.getSelection();
            if (!sel.rangeCount) return;
            const range = sel.getRangeAt(0);
            range.deleteContents();
            const temp = document.createElement('div');
            temp.innerHTML = html;
            const frag = document.createDocumentFragment();
            let lastNode;
            while (temp.firstChild) {
                lastNode = frag.appendChild(temp.firstChild);
            }
            range.insertNode(frag);
            if (lastNode) {
                const newRange = document.createRange();
                newRange.setStartAfter(lastNode);
                newRange.collapse(true);
                sel.removeAllRanges();
                sel.addRange(newRange);
            }
        }

        function toggleCheckbox(cb) {
            setTimeout(notifyChange, 10);
        }

        // Selection save/restore
        function saveSelection() {
            const sel = window.getSelection();
            if (!sel.rangeCount) return null;
            const range = sel.getRangeAt(0);
            return { startOffset: getTextOffset(editor, range.startContainer, range.startOffset) };
        }

        function restoreSelection(saved) {
            if (!saved) return;
            try {
                const pos = getNodeAtOffset(editor, saved.startOffset);
                if (pos) {
                    const range = document.createRange();
                    range.setStart(pos.node, pos.offset);
                    range.collapse(true);
                    const sel = window.getSelection();
                    sel.removeAllRanges();
                    sel.addRange(range);
                }
            } catch(e) {}
        }

        function getTextOffset(root, node, offset) {
            const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
            let total = 0;
            let current;
            while (current = walker.nextNode()) {
                if (current === node) return total + offset;
                total += current.textContent.length;
            }
            return total + offset;
        }

        function getNodeAtOffset(root, targetOffset) {
            const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
            let total = 0;
            let current;
            while (current = walker.nextNode()) {
                if (total + current.textContent.length >= targetOffset) {
                    return { node: current, offset: targetOffset - total };
                }
                total += current.textContent.length;
            }
            return null;
        }

        function clearFindHighlights() {
            const matches = Array.from(editor.querySelectorAll('mark.mde-find-match'));
            for (const match of matches) {
                match.replaceWith(document.createTextNode(match.textContent || ''));
            }
            editor.normalize();
        }

        function updateFindHighlights(isPresented, query, caseSensitive) {
            findState.query = query || '';
            findState.caseSensitive = !!caseSensitive;
            clearFindHighlights();

            if (!isPresented || !query) {
                return { count: 0, current: 0 };
            }

            const specialCharacters = new Set(['.', '*', '+', '?', '^', '$', '{', '}', '(', ')', '|', '[', ']', '\\']);
            const pattern = Array.from(query).map(character => specialCharacters.has(character) ? '\\\\' + character : character).join('');
            const flags = caseSensitive ? 'g' : 'gi';
            const regex = new RegExp(pattern, flags);
            const walker = document.createTreeWalker(editor, NodeFilter.SHOW_TEXT, {
                acceptNode(node) {
                    if (!node.textContent || !node.textContent.trim()) return NodeFilter.FILTER_REJECT;
                    if (node.parentElement && node.parentElement.closest('mark.mde-find-match')) return NodeFilter.FILTER_REJECT;
                    return NodeFilter.FILTER_ACCEPT;
                }
            });

            const nodes = [];
            let current;
            while (current = walker.nextNode()) {
                nodes.push(current);
            }

            for (const node of nodes) {
                const nodeText = node.textContent;
                regex.lastIndex = 0;
                let match;
                let lastIndex = 0;
                let didMatch = false;
                const fragment = document.createDocumentFragment();

                while ((match = regex.exec(nodeText)) !== null) {
                    didMatch = true;
                    const before = nodeText.slice(lastIndex, match.index);
                    if (before) fragment.appendChild(document.createTextNode(before));

                    const marker = document.createElement('mark');
                    marker.className = 'mde-find-match';
                    marker.textContent = match[0];
                    fragment.appendChild(marker);

                    lastIndex = match.index + match[0].length;
                    if (match[0].length === 0) break;
                }

                if (!didMatch) continue;

                const after = nodeText.slice(lastIndex);
                if (after) fragment.appendChild(document.createTextNode(after));
                node.parentNode.replaceChild(fragment, node);
            }

            const matches = Array.from(editor.querySelectorAll('mark.mde-find-match'));
            if (!matches.length) {
                return { count: 0, current: 0 };
            }

            matches[0].classList.add('current');
            matches[0].scrollIntoView({ block: 'center', behavior: 'smooth' });
            return { count: matches.length, current: 1 };
        }

        function moveFindMatch(step) {
            const matches = Array.from(editor.querySelectorAll('mark.mde-find-match'));
            if (!matches.length) {
                return { count: 0, current: 0 };
            }

            let index = matches.findIndex(match => match.classList.contains('current'));
            if (index < 0) index = 0;
            matches[index].classList.remove('current');
            index = (index + step + matches.length) % matches.length;
            matches[index].classList.add('current');
            matches[index].scrollIntoView({ block: 'center', behavior: 'smooth' });
            return { count: matches.length, current: index + 1 };
        }

        function findNextMatch() {
            return moveFindMatch(1);
        }

        function findPreviousMatch() {
            return moveFindMatch(-1);
        }

        function replaceCurrentMatch(replacement) {
            const current = editor.querySelector('mark.mde-find-match.current');
            if (!current) {
                return { count: 0, current: 0 };
            }

            current.replaceWith(document.createTextNode(replacement));
            editor.normalize();
            notifyChange();
            return updateFindHighlights(true, findState.query, findState.caseSensitive);
        }

        function replaceAllMatches(replacement) {
            const matches = Array.from(editor.querySelectorAll('mark.mde-find-match'));
            for (const match of matches) {
                match.replaceWith(document.createTextNode(replacement));
            }
            editor.normalize();
            notifyChange();
            return updateFindHighlights(true, findState.query, findState.caseSensitive);
        }

        // Change notification
        function notifyChange() {
            if (isSettingContent) return;
            clearTimeout(debounceTimer);
            debounceTimer = setTimeout(() => {
                updateFocusMode();
                const md = getMarkdown();
                window.webkit.messageHandlers.contentChanged.postMessage(md);
            }, 300);
        }

        editor.addEventListener('input', notifyChange);
        editor.addEventListener('keyup', updateFocusMode);
        editor.addEventListener('mouseup', updateFocusMode);
        editor.addEventListener('focus', updateFocusMode);
        document.addEventListener('selectionchange', () => {
            const sel = window.getSelection();
            if (sel && editor.contains(sel.anchorNode)) {
                updateFocusMode();
            }
        });
        editor.addEventListener('paste', function(e) {
            e.preventDefault();
            const text = e.clipboardData.getData('text/plain');
            document.execCommand('insertText', false, text);
        });

        // Context menu support (right-click formatting)
        editor.addEventListener('contextmenu', function(e) {
            // Let native context menu handle it, formatting via Swift menu
        });

        // Notify Swift that editor is ready
        window.webkit.messageHandlers.ready.postMessage('ok');
        </script>
        </body>
        </html>
        """
    }
}
