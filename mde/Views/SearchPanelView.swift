import SwiftUI
import Combine

struct SearchPanelView: View {
    @EnvironmentObject var appState: AppState
    @Binding var isPresented: Bool
    @StateObject private var viewModel = SearchPanelViewModel()
    @FocusState private var isSearchFieldFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    HeroIcon(.magnifyingGlass, size: 17)
                        .foregroundColor(.secondary)

                    TextField("Search across all workspace files", text: $viewModel.query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .focused($isSearchFieldFocused)

                    if !viewModel.query.isEmpty {
                        Button {
                            viewModel.query = ""
                        } label: {
                            HeroIcon(.xCircle, size: 16)
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        isPresented = false
                    } label: {
                        HeroIcon(.xMark, size: 16)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

                Group {
                    if viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        SearchEmptyStateView(
                            icon: .documentMagnifyingGlass,
                            title: "Search all workspace files",
                            message: "Type to search Markdown and text files."
                        )
                    } else if viewModel.isSearching {
                        VStack(spacing: 12) {
                            Spacer()
                            ProgressView()
                            Text("Searching…")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                    } else if viewModel.groups.isEmpty {
                        SearchEmptyStateView(
                            icon: .magnifyingGlass,
                            title: "No results",
                            message: "Try a different search term."
                        )
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 14) {
                                ForEach(viewModel.groups) { group in
                                    SearchResultGroupView(group: group) { result in
                                        appState.revealSearchResult(
                                            fileURL: result.fileURL,
                                            selectedRange: result.selectedRange,
                                            lineNumber: result.lineNumber
                                        )
                                        isPresented = false
                                    }
                                }
                            }
                            .padding(.horizontal, 2)
                            .padding(.bottom, 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(20)
            .frame(width: 820, height: 560)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
        }
        .onAppear {
            viewModel.updateWorkspaces(appState.workspaceFolders)
            isSearchFieldFocused = true
        }
        .onChange(of: appState.workspaceFolders) { folders in
            viewModel.updateWorkspaces(folders)
        }
        .onExitCommand {
            isPresented = false
        }
    }
}

private struct SearchResultGroupView: View {
    let group: SearchResultGroup
    let onSelect: (SearchResultItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.fileURL.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                Text(group.fileURL.path)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)

            VStack(spacing: 0) {
                ForEach(Array(group.results.enumerated()), id: \.element.id) { index, result in
                    Button {
                        onSelect(result)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(result.lineNumber)")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(width: 36, alignment: .trailing)

                            SearchSnippetView(result: result)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < group.results.count - 1 {
                        Divider()
                            .padding(.leading, 60)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
    }
}

private struct SearchSnippetView: View {
    let result: SearchResultItem

    var body: some View {
        highlightedText
            .font(.system(size: 12, design: .monospaced))
            .foregroundColor(.primary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
    }

    private var highlightedText: Text {
        let snippet = result.snippet as NSString
        let range = result.highlightRange

        guard range.location != NSNotFound,
              range.location + range.length <= snippet.length else {
            return Text(result.snippet)
        }

        let prefix = snippet.substring(to: range.location)
        let match = snippet.substring(with: range)
        let suffix = snippet.substring(from: range.location + range.length)

        return Text(prefix)
        + Text(match)
            .fontWeight(.semibold)
            .foregroundColor(.accentColor)
        + Text(suffix)
    }
}

private struct SearchEmptyStateView: View {
    let icon: HeroIconName
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            HeroIcon(icon, size: 30)
                .foregroundColor(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct SearchResultGroup: Identifiable {
    let id = UUID()
    let fileURL: URL
    let results: [SearchResultItem]
}

private struct SearchResultItem: Identifiable {
    let id = UUID()
    let fileURL: URL
    let lineNumber: Int
    let snippet: String
    let highlightRange: NSRange
    let selectedRange: NSRange
}

private final class SearchPanelViewModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var groups: [SearchResultGroup] = []
    @Published private(set) var isSearching = false

    private var workspaceFolders: [WorkspaceFolder] = []
    private var cancellables = Set<AnyCancellable>()
    private var searchGeneration = 0
    private var currentSearchToken: SearchCancellationToken?
    private let ignoredDirectoryNames: Set<String> = ["node_modules", "build", "dist", "DerivedData", ".build", "Pods"]
    private let maxResultFiles = 250
    private let maxMatchesPerFile = 100

    init() {
        $query
            .removeDuplicates()
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] query in
                self?.runSearch(for: query)
            }
            .store(in: &cancellables)
    }

    func updateWorkspaces(_ folders: [WorkspaceFolder]) {
        workspaceFolders = folders
        runSearch(for: query)
    }

    private func runSearch(for query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchGeneration += 1
        let generation = searchGeneration
        currentSearchToken?.cancel()

        guard !trimmedQuery.isEmpty else {
            groups = []
            isSearching = false
            return
        }

        isSearching = true
        let folders = workspaceFolders
        let token = SearchCancellationToken()
        currentSearchToken = token

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fileManager = FileManager.default
            var groupedResults: [SearchResultGroup] = []

            for folder in folders {
                guard !token.isCancelled else { return }
                groupedResults.append(contentsOf: self.search(in: folder.url, query: trimmedQuery, fileManager: fileManager, token: token))
                if groupedResults.count >= self.maxResultFiles {
                    groupedResults = Array(groupedResults.prefix(self.maxResultFiles))
                    break
                }
            }

            groupedResults.sort {
                if $0.results.count == $1.results.count {
                    return $0.fileURL.path.localizedCaseInsensitiveCompare($1.fileURL.path) == .orderedAscending
                }
                return $0.results.count > $1.results.count
            }

            DispatchQueue.main.async {
                guard generation == self.searchGeneration, !token.isCancelled else { return }
                self.groups = groupedResults
                self.isSearching = false
            }
        }
    }

    private func search(in folderURL: URL, query: String, fileManager: FileManager, token: SearchCancellationToken) -> [SearchResultGroup] {
        guard let enumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var groups: [SearchResultGroup] = []

        for case let fileURL as URL in enumerator {
            guard !token.isCancelled else { break }
            let values = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            if values?.isDirectory == true {
                if ignoredDirectoryNames.contains(fileURL.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard MarkdownFileSupport.isEditableTextFile(fileURL) else { continue }
            guard values?.isRegularFile == true else { continue }

            let results = searchFile(at: fileURL, query: query, token: token)
            if !results.isEmpty {
                groups.append(SearchResultGroup(fileURL: fileURL, results: results))
                if groups.count >= maxResultFiles {
                    break
                }
            }
        }

        return groups
    }

    private func searchFile(at fileURL: URL, query: String, token: SearchCancellationToken) -> [SearchResultItem] {
        guard let content = readTextFile(at: fileURL) else { return [] }
        let nsContent = content as NSString
        var results: [SearchResultItem] = []
        var lineNumber = 1
        var location = 0

        while location < nsContent.length {
            guard !token.isCancelled, results.count < maxMatchesPerFile else { break }
            let lineRange = nsContent.lineRange(for: NSRange(location: location, length: 0))
            let lineText = nsContent.substring(with: lineRange)
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")

            if !lineText.isEmpty {
                let nsLine = lineText as NSString
                var searchLocation = 0

                while searchLocation < nsLine.length {
                    guard !token.isCancelled, results.count < maxMatchesPerFile else { break }
                    let range = nsLine.range(
                        of: query,
                        options: [.caseInsensitive, .diacriticInsensitive],
                        range: NSRange(location: searchLocation, length: nsLine.length - searchLocation)
                    )

                    guard range.location != NSNotFound else { break }

                    let snippet = makeSnippet(from: lineText, matchRange: range)
                    results.append(
                        SearchResultItem(
                            fileURL: fileURL,
                            lineNumber: lineNumber,
                            snippet: snippet.text,
                            highlightRange: snippet.highlightRange,
                            selectedRange: NSRange(location: lineRange.location + range.location, length: range.length)
                        )
                    )

                    let nextLocation = range.location + max(range.length, 1)
                    guard nextLocation > searchLocation else { break }
                    searchLocation = nextLocation
                }
            }

            location = NSMaxRange(lineRange)
            lineNumber += 1
        }

        return results
    }

    private func readTextFile(at fileURL: URL) -> String? {
        if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
            return content
        }

        var detectedEncoding = String.Encoding.utf8
        return try? String(contentsOf: fileURL, usedEncoding: &detectedEncoding)
    }

    private func makeSnippet(from line: String, matchRange: NSRange) -> (text: String, highlightRange: NSRange) {
        let nsLine = line as NSString
        let start = max(0, matchRange.location - 40)
        let end = min(nsLine.length, matchRange.location + matchRange.length + 60)
        var text = nsLine.substring(with: NSRange(location: start, length: end - start))
        var highlightRange = NSRange(location: matchRange.location - start, length: matchRange.length)

        if start > 0 {
            text = "…" + text
            highlightRange.location += 1
        }

        if end < nsLine.length {
            text += "…"
        }

        return (text, highlightRange)
    }
}

private final class SearchCancellationToken {
    private(set) var isCancelled = false

    func cancel() {
        isCancelled = true
    }
}
