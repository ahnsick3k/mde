import SwiftUI
import Combine

enum MarkdownFormatting {
    case bold, italic, strikethrough
    case heading1, heading2, heading3
    case codeInline, codeBlock
    case bulletList, numberedList, taskList
    case link, image, blockquote, horizontalRule, table
}

class AppState: ObservableObject {
    // MARK: - UI State
    @Published var showSidebar = true
    @Published var showSettings = false
    @Published var sidebarVisibility: NavigationSplitViewVisibility = .automatic
    @Published var preferredColorScheme: ColorScheme? = nil

    // MARK: - Theme
    @Published var theme: Theme {
        didSet { theme.save() }
    }

    // MARK: - File State
    @Published var rootDirectory: URL?
    @Published var fileTree: [FileItem] = []
    @Published var selectedFile: FileItem?
    @Published var currentContent: String = ""
    @Published var isEdited: Bool = false

    // MARK: - Editor State
    @Published var formattingAction: MarkdownFormatting?

    private var cancellables = Set<AnyCancellable>()
    private let defaultRoot = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Documents/mde-notes")

    init() {
        self.theme = Theme.load()

        $currentContent
            .dropFirst()
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.isEdited = true
            }
            .store(in: &cancellables)
    }

    // MARK: - File Operations

    func loadRootDirectory() {
        let root = rootDirectory ?? defaultRoot
        if !FileManager.default.fileExists(atPath: root.path) {
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }
        rootDirectory = root
        refreshFileTree()
    }

    func refreshFileTree() {
        guard let root = rootDirectory else { return }
        fileTree = loadDirectory(at: root)
    }

    private func loadDirectory(at url: URL) -> [FileItem] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return contents
            .sorted { a, b in
                let aIsDir = (try? a.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let bIsDir = (try? b.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if aIsDir != bIsDir { return aIsDir }
                return a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending
            }
            .compactMap { url -> FileItem? in
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if !isDir {
                    let ext = url.pathExtension.lowercased()
                    guard ["md", "markdown", "txt"].contains(ext) else { return nil }
                }
                let children = isDir ? loadDirectory(at: url) : nil
                return FileItem(url: url, isDirectory: isDir, children: children)
            }
    }

    func selectFile(_ file: FileItem) {
        if isEdited { saveCurrentFile() }
        selectedFile = file
        if !file.isDirectory {
            currentContent = (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
            isEdited = false
        }
    }

    func saveCurrentFile() {
        guard let file = selectedFile, !file.isDirectory else { return }
        try? currentContent.write(to: file.url, atomically: true, encoding: .utf8)
        isEdited = false
    }

    func createNewFile() {
        guard let root = rootDirectory else { return }
        let name = "Untitled-\(Date().formatted(.dateTime.year().month().day().hour().minute().second())).md"
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: ",", with: "")
        let url = root.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        refreshFileTree()
        if let newFile = findFileItem(url: url, in: fileTree) {
            selectFile(newFile)
        }
    }

    private func findFileItem(url: URL, in items: [FileItem]) -> FileItem? {
        for item in items {
            if item.url == url { return item }
            if let children = item.children, let found = findFileItem(url: url, in: children) {
                return found
            }
        }
        return nil
    }

    func openFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            rootDirectory = url
            refreshFileTree()
        }
    }

    func deleteFile(_ file: FileItem) {
        try? FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
        if selectedFile?.url == file.url {
            selectedFile = nil
            currentContent = ""
        }
        refreshFileTree()
    }

    // MARK: - Formatting

    func applyFormatting(_ formatting: MarkdownFormatting) {
        formattingAction = formatting
    }
}
