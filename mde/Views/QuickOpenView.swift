import SwiftUI
import AppKit

struct QuickOpenView: View {
    @EnvironmentObject var appState: AppState
    @Binding var isPresented: Bool
    @State private var query = ""
    @State private var results: [QuickOpenResult] = []
    @State private var selectionIndex = 0
    @State private var indexedFiles: [URL] = []
    @State private var isIndexing = false
    @State private var indexGeneration = 0
    @State private var resultGeneration = 0
    private let ignoredDirectoryNames: Set<String> = ["node_modules", "build", "dist", "DerivedData", ".build", "Pods"]
    private let maxResults = 200

    var body: some View {
        ZStack {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    HeroIcon(.documentMagnifyingGlass, size: 17)
                        .foregroundColor(.secondary)

                    QuickOpenInputField(
                        text: $query,
                        placeholder: "Quick Open",
                        onMoveUp: moveSelectionUp,
                        onMoveDown: moveSelectionDown,
                        onSubmit: openSelectedFile,
                        onEscape: { isPresented = false }
                    )
                    .frame(height: 24)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)

                Divider()

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if results.isEmpty {
                                VStack(spacing: 10) {
                                    Spacer(minLength: 36)
                                    HeroIcon(isIndexing ? .arrowPath : .folder, size: 28)
                                        .foregroundColor(.secondary)
                                    Text(isIndexing ? "Indexing files" : (query.isEmpty ? "No files available" : "No matching files"))
                                        .font(.headline)
                                    Text(isIndexing ? "Scanning workspace folders." : (query.isEmpty ? "Open a workspace folder to browse files." : "Try a broader file name."))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer(minLength: 36)
                                }
                                .frame(maxWidth: .infinity)
                            } else {
                                ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                                    Button {
                                        open(result)
                                    } label: {
                                        HStack(spacing: 12) {
                                            HeroIcon(iconName(for: result.url), size: 16)
                                                .foregroundColor(.secondary)
                                                .frame(width: 16)

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(result.url.lastPathComponent)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .frame(maxWidth: .infinity, alignment: .leading)

                                                Text(result.parentPath)
                                                    .font(.system(size: 11))
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(1)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                            }

                                            Spacer()
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(index == selectionIndex ? Color.accentColor.opacity(0.18) : Color.clear)
                                        )
                                        .padding(.horizontal, 8)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(result.id)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .frame(maxHeight: 380)
                    .onChange(of: selectionIndex) { index in
                        guard results.indices.contains(index) else { return }
                        withAnimation(.easeInOut(duration: 0.12)) {
                            proxy.scrollTo(results[index].id, anchor: .center)
                        }
                    }
                }
            }
            .frame(width: 640)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
        }
        .onAppear {
            refreshIndex()
            rebuildResults()
        }
        .onChange(of: query) { _ in
            rebuildResults()
        }
        .onChange(of: appState.workspaceFolders) { _ in
            refreshIndex()
        }
        .onExitCommand {
            isPresented = false
        }
    }

    private func rebuildResults() {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = allFiles()
        resultGeneration += 1
        let generation = resultGeneration

        DispatchQueue.global(qos: .userInitiated).async {
            let computed: [QuickOpenResult] = files.compactMap { fileURL -> QuickOpenResult? in
                let parentPath = fileURL.deletingLastPathComponent().path
                let score = quickOpenScore(for: fileURL, query: trimmedQuery)
                guard score != nil || trimmedQuery.isEmpty else { return nil }
                return QuickOpenResult(url: fileURL, parentPath: parentPath, score: score ?? 0)
            }
            .sorted { lhs, rhs in
                if lhs.score == rhs.score {
                    return lhs.url.path.localizedCaseInsensitiveCompare(rhs.url.path) == .orderedAscending
                }
                return lhs.score > rhs.score
            }
            .prefix(maxResults)
            .map { $0 }

            DispatchQueue.main.async {
                guard generation == resultGeneration else { return }
                results = computed
                if selectionIndex >= results.count {
                    selectionIndex = max(0, results.count - 1)
                }
            }
        }
    }

    private func allFiles() -> [URL] {
        indexedFiles
    }

    private func refreshIndex() {
        let folders = appState.workspaceFolders
        indexGeneration += 1
        let generation = indexGeneration
        isIndexing = true

        DispatchQueue.global(qos: .userInitiated).async {
            let fileManager = FileManager.default
            var urls = Set<URL>()

            for folder in folders {
                guard let enumerator = fileManager.enumerator(
                    at: folder.url,
                    includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else { continue }

                for case let fileURL as URL in enumerator {
                    let values = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
                    if values?.isDirectory == true {
                        if ignoredDirectoryNames.contains(fileURL.lastPathComponent) {
                            enumerator.skipDescendants()
                        }
                        continue
                    }

                    guard MarkdownFileSupport.isEditableTextFile(fileURL) else { continue }
                    guard values?.isRegularFile == true else { continue }
                    urls.insert(fileURL)
                }
            }

            let sorted = urls.sorted { $0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending }
            DispatchQueue.main.async {
                guard generation == indexGeneration else { return }
                indexedFiles = sorted
                isIndexing = false
                rebuildResults()
            }
        }
    }

    private func quickOpenScore(for url: URL, query: String) -> Int? {
        guard !query.isEmpty else { return 0 }

        let fileName = url.lastPathComponent.lowercased()
        let path = url.path.lowercased()
        let loweredQuery = query.lowercased()

        var bestScore: Int?
        if let score = fuzzyScore(candidate: fileName, query: loweredQuery) {
            bestScore = score * 3
        }
        if let score = fuzzyScore(candidate: path, query: loweredQuery) {
            bestScore = max(bestScore ?? Int.min, score)
        }
        return bestScore
    }

    private func fuzzyScore(candidate: String, query: String) -> Int? {
        guard !query.isEmpty else { return 0 }
        if candidate == query { return 1200 }

        if candidate.hasPrefix(query) {
            return 1000 - max(0, candidate.count - query.count)
        }

        if let range = candidate.range(of: query) {
            let start = candidate.distance(from: candidate.startIndex, to: range.lowerBound)
            return 850 - start
        }

        var score = 0
        var searchStart = candidate.startIndex
        var lastMatchIndex: String.Index?
        var firstMatchOffset: Int?

        for scalar in query {
            guard let matchIndex = candidate[searchStart...].firstIndex(of: scalar) else {
                return nil
            }

            let offset = candidate.distance(from: candidate.startIndex, to: matchIndex)
            if firstMatchOffset == nil {
                firstMatchOffset = offset
            }

            score += 24

            if let lastMatchIndex, candidate.index(after: lastMatchIndex) == matchIndex {
                score += 18
            }

            if offset == 0 {
                score += 14
            } else {
                let previous = candidate[candidate.index(before: matchIndex)]
                if previous == "/" || previous == "-" || previous == "_" || previous == " " {
                    score += 12
                }
            }

            lastMatchIndex = matchIndex
            searchStart = candidate.index(after: matchIndex)
        }

        score += max(0, 120 - (firstMatchOffset ?? 0))
        score -= max(0, candidate.count - query.count)
        return score
    }

    private func moveSelectionUp() {
        guard !results.isEmpty else { return }
        selectionIndex = max(selectionIndex - 1, 0)
    }

    private func moveSelectionDown() {
        guard !results.isEmpty else { return }
        selectionIndex = min(selectionIndex + 1, results.count - 1)
    }

    private func openSelectedFile() {
        guard results.indices.contains(selectionIndex) else { return }
        open(results[selectionIndex])
    }

    private func open(_ result: QuickOpenResult) {
        appState.openFile(at: result.url)
        isPresented = false
    }

    private func iconName(for url: URL) -> HeroIconName {
        if MarkdownFileSupport.isMarkdownFile(url) { return .documentText }
        return .document
    }
}

private struct QuickOpenResult: Identifiable {
    let id = UUID()
    let url: URL
    let parentPath: String
    let score: Int
}

private struct QuickOpenInputField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onSubmit: () -> Void
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> KeyHandlingTextField {
        let textField = KeyHandlingTextField()
        textField.delegate = context.coordinator
        textField.placeholderString = placeholder
        textField.font = .systemFont(ofSize: 15)
        textField.isBordered = false
        textField.drawsBackground = false
        textField.focusRingType = .none
        textField.lineBreakMode = .byTruncatingTail
        textField.onMoveUp = onMoveUp
        textField.onMoveDown = onMoveDown
        textField.onSubmit = onSubmit
        textField.onEscape = onEscape

        DispatchQueue.main.async {
            textField.window?.makeFirstResponder(textField)
        }

        return textField
    }

    func updateNSView(_ textField: KeyHandlingTextField, context: Context) {
        if textField.stringValue != text {
            textField.stringValue = text
        }
        textField.placeholderString = placeholder
        textField.onMoveUp = onMoveUp
        textField.onMoveDown = onMoveDown
        textField.onSubmit = onSubmit
        textField.onEscape = onEscape
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: QuickOpenInputField

        init(_ parent: QuickOpenInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let textField = notification.object as? NSTextField else { return }
            parent.text = textField.stringValue
        }
    }
}

private final class KeyHandlingTextField: NSTextField {
    var onMoveUp: () -> Void = {}
    var onMoveDown: () -> Void = {}
    var onSubmit: () -> Void = {}
    var onEscape: () -> Void = {}

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 125:
            onMoveDown()
        case 126:
            onMoveUp()
        case 36, 76:
            onSubmit()
        case 53:
            onEscape()
        default:
            super.keyDown(with: event)
        }
    }
}
