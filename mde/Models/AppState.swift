import SwiftUI
import Combine

enum MarkdownFormatting {
    case bold, italic, strikethrough
    case heading1, heading2, heading3
    case codeInline, codeBlock
    case bulletList, numberedList, taskList
    case link, image, blockquote, horizontalRule, table
}

enum FileSortOrder: String, CaseIterable {
    case name = "Name"
    case dateCreated = "Date Created"
    case size = "Size"
}

struct OpenTab: Identifiable, Equatable, Hashable {
    let id: UUID
    let file: FileItem
    var content: String
    var isEdited: Bool

    init(file: FileItem, content: String = "") {
        self.id = UUID()
        self.file = file
        self.content = content
        self.isEdited = false
    }

    static func == (lhs: OpenTab, rhs: OpenTab) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct WorkspaceFolder: Identifiable, Equatable, Codable {
    let id: UUID
    let url: URL
    var isExpanded: Bool

    var name: String { url.lastPathComponent }

    init(url: URL, isExpanded: Bool = true) {
        self.id = UUID()
        self.url = url
        self.isExpanded = isExpanded
    }

    static func == (lhs: WorkspaceFolder, rhs: WorkspaceFolder) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url && lhs.isExpanded == rhs.isExpanded
    }
}

class AppState: ObservableObject {
    // MARK: - UI State
    @Published var showSettings = false
    @Published var sidebarVisibility: NavigationSplitViewVisibility = .automatic
    @Published var preferredColorScheme: ColorScheme? = nil

    // MARK: - Theme
    @Published var theme: Theme {
        didSet { theme.save() }
    }

    // MARK: - Workspace Folders (multi-directory accordion)
    @Published var workspaceFolders: [WorkspaceFolder] = []
    @Published var folderFileTrees: [URL: [FileItem]] = [:]

    // MARK: - File State
    @Published var rootDirectory: URL?
    @Published var fileTree: [FileItem] = []
    @Published var selectedFile: FileItem?
    @Published var currentContent: String = ""
    @Published var isEdited: Bool = false

    // MARK: - Tabs
    @Published var openTabs: [OpenTab] = []
    @Published var activeTabId: UUID?

    // MARK: - Sorting
    @Published var sortOrder: FileSortOrder = .name

    // MARK: - Editor State
    @Published var formattingAction: MarkdownFormatting?
    @Published var zoomLevel: CGFloat = 1.0

    // MARK: - General Settings
    @Published var autoSaveOnSwitch: Bool = true
    @Published var confirmCloseEditedTab: Bool = false
    @Published var restoreTabsOnLaunch: Bool = false
    @Published var defaultEditorMode: Int = 0

    // MARK: - Window Reference (for multi-window command routing)
    weak var windowRef: NSWindow?

    func zoomIn() {
        zoomLevel = min(zoomLevel + 0.1, 3.0)
    }

    func zoomOut() {
        zoomLevel = max(zoomLevel - 0.1, 0.5)
    }

    func zoomReset() {
        zoomLevel = 1.0
    }

    private var cancellables = Set<AnyCancellable>()
    private let defaultRoot = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Documents/mde-notes")

    private static var workspacesURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("mde")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("workspaces.json")
    }

    init() {
        self.theme = Theme.load()
        loadWorkspaceFolders()

        $currentContent
            .dropFirst()
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.isEdited = true
                if let idx = self.openTabs.firstIndex(where: { $0.id == self.activeTabId }) {
                    self.openTabs[idx].content = self.currentContent
                    self.openTabs[idx].isEdited = true
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Workspace Folder Management

    func loadWorkspaceFolders() {
        if let data = try? Data(contentsOf: Self.workspacesURL),
           let folders = try? JSONDecoder().decode([WorkspaceFolder].self, from: data) {
            workspaceFolders = folders
        }
    }

    func saveWorkspaceFolders() {
        if let data = try? JSONEncoder().encode(workspaceFolders) {
            try? data.write(to: Self.workspacesURL, options: .atomic)
        }
    }

    func addWorkspaceFolder(_ url: URL) {
        guard !workspaceFolders.contains(where: { $0.url == url }) else { return }
        let folder = WorkspaceFolder(url: url)
        workspaceFolders.append(folder)
        saveWorkspaceFolders()
        refreshFolderTree(for: url)
    }

    func removeWorkspaceFolder(_ folder: WorkspaceFolder) {
        workspaceFolders.removeAll { $0.id == folder.id }
        folderFileTrees.removeValue(forKey: folder.url)
        saveWorkspaceFolders()
    }

    func toggleFolderExpanded(_ folder: WorkspaceFolder) {
        if let idx = workspaceFolders.firstIndex(where: { $0.id == folder.id }) {
            workspaceFolders[idx].isExpanded.toggle()
            saveWorkspaceFolders()
        }
    }

    func toggleFileItemExpanded(_ item: FileItem) {
        for folderURL in folderFileTrees.keys {
            if var items = folderFileTrees[folderURL] {
                if toggleExpanded(url: item.url, in: &items) {
                    objectWillChange.send()
                    folderFileTrees[folderURL] = items
                    return
                }
            }
        }
    }

    private func toggleExpanded(url: URL, in items: inout [FileItem]) -> Bool {
        for i in items.indices {
            if items[i].url == url {
                items[i].isExpanded.toggle()
                return true
            }
            if items[i].children != nil {
                if toggleExpanded(url: url, in: &items[i].children!) {
                    return true
                }
            }
        }
        return false
    }

    func refreshAllFolderTrees() {
        for folder in workspaceFolders {
            refreshFolderTree(for: folder.url)
        }
    }

    func refreshFolderTree(for url: URL) {
        folderFileTrees[url] = loadDirectory(at: url)
    }

    // MARK: - File Operations

    func loadRootDirectory() {
        let root = rootDirectory ?? defaultRoot
        if !FileManager.default.fileExists(atPath: root.path) {
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }
        rootDirectory = root

        if workspaceFolders.isEmpty {
            addWorkspaceFolder(root)
        }
        refreshAllFolderTrees()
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
            includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return contents
            .sorted { a, b in
                let aIsDir = (try? a.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let bIsDir = (try? b.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if aIsDir != bIsDir { return aIsDir }

                switch sortOrder {
                case .name:
                    return a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending
                case .dateCreated:
                    let aDate = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                    let bDate = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                    return aDate > bDate
                case .size:
                    let aSize = (try? a.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    let bSize = (try? b.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    return aSize > bSize
                }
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
        DispatchQueue.main.async { [self] in
            selectedFile = file
            if !file.isDirectory {
                openInTab(file)
            }
        }
    }

    // MARK: - Tab Management

    func openInTab(_ file: FileItem) {
        if let existingTab = openTabs.first(where: { $0.file.url == file.url }) {
            activeTabId = existingTab.id
            currentContent = existingTab.content
            isEdited = existingTab.isEdited
        } else {
            let content = (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
            let tab = OpenTab(file: file, content: content)
            openTabs.append(tab)
            activeTabId = tab.id
            currentContent = content
            isEdited = false
        }
        selectedFile = file
    }

    func closeTab(_ tab: OpenTab) {
        if tab.isEdited {
            try? tab.content.write(to: tab.file.url, atomically: true, encoding: .utf8)
        }
        openTabs.removeAll { $0.id == tab.id }
        if activeTabId == tab.id {
            if let lastTab = openTabs.last {
                activeTabId = lastTab.id
                selectedFile = lastTab.file
                currentContent = lastTab.content
                isEdited = lastTab.isEdited
            } else {
                activeTabId = nil
                selectedFile = nil
                currentContent = ""
                isEdited = false
            }
        }
    }

    func switchToTab(_ tab: OpenTab) {
        if isEdited, let idx = openTabs.firstIndex(where: { $0.id == activeTabId }) {
            openTabs[idx].content = currentContent
            openTabs[idx].isEdited = true
        }
        activeTabId = tab.id
        selectedFile = tab.file
        currentContent = tab.content
        isEdited = tab.isEdited
    }

    func saveCurrentFile() {
        guard let file = selectedFile, !file.isDirectory else { return }
        // Request latest content from editor (flushes pending JS debounce)
        NotificationCenter.default.post(name: .mdeFlushContent, object: nil)
        // Save after brief delay to allow JS→Swift content flush
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            try? self.currentContent.write(to: file.url, atomically: true, encoding: .utf8)
            self.isEdited = false
            if let idx = self.openTabs.firstIndex(where: { $0.id == self.activeTabId }) {
                self.openTabs[idx].isEdited = false
            }
        }
    }

    func createNewFile() {
        guard let root = rootDirectory else { return }
        createNewFile(in: root)
    }

    func createNewFile(in directory: URL) {
        let name = "Untitled-\(Date().formatted(.dateTime.year().month().day().hour().minute().second())).md"
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: ",", with: "")
        let url = directory.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        refreshFileTree()
        refreshFolderTree(for: directory)
        if let newFile = findFileItem(url: url, in: fileTree) ?? findFileInFolderTrees(url: url) {
            selectFile(newFile)
        }
    }

    private func findFileInFolderTrees(url: URL) -> FileItem? {
        for (_, items) in folderFileTrees {
            if let found = findFileItem(url: url, in: items) { return found }
        }
        return nil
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
            addWorkspaceFolder(url)
            refreshFileTree()
        }
    }

    func deleteFile(_ file: FileItem) {
        try? FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
        if let tab = openTabs.first(where: { $0.file.url == file.url }) {
            closeTab(tab)
        }
        if selectedFile?.url == file.url {
            selectedFile = nil
            currentContent = ""
        }
        refreshFileTree()
        refreshAllFolderTrees()
    }

    func renameFile(_ file: FileItem) {
        let alert = NSAlert()
        alert.messageText = "Rename"
        alert.informativeText = "Enter a new name:"
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.stringValue = file.url.lastPathComponent
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newName = input.stringValue.trimmingCharacters(in: .whitespaces)
        guard !newName.isEmpty, newName != file.url.lastPathComponent else { return }

        let newURL = file.url.deletingLastPathComponent().appendingPathComponent(newName)
        do {
            try FileManager.default.moveItem(at: file.url, to: newURL)
            refreshFileTree()
            refreshAllFolderTrees()
            // Update selection if renamed file was selected
            if selectedFile?.url == file.url {
                if let newFile = findFileInFolderTrees(url: newURL) ?? findFileItem(url: newURL, in: fileTree) {
                    selectFile(newFile)
                }
            }
        } catch {
            let errAlert = NSAlert(error: error)
            errAlert.runModal()
        }
    }

    func moveFile(_ file: FileItem, to destinationDirectory: URL) {
        let destination = destinationDirectory.appendingPathComponent(file.url.lastPathComponent)
        guard file.url != destination else { return }
        try? FileManager.default.moveItem(at: file.url, to: destination)
        refreshFileTree()
        refreshAllFolderTrees()
    }

    func setSortOrder(_ order: FileSortOrder) {
        sortOrder = order
        refreshFileTree()
        refreshAllFolderTrees()
    }

    // MARK: - Formatting

    func applyFormatting(_ formatting: MarkdownFormatting) {
        formattingAction = formatting
    }
}
