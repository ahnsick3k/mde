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
    var file: FileItem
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

struct EditorFocusRequest: Equatable {
    let id: UUID
    let fileURL: URL
    let selectedRange: NSRange
    let lineNumber: Int

    init(fileURL: URL, selectedRange: NSRange, lineNumber: Int) {
        self.id = UUID()
        self.fileURL = fileURL
        self.selectedRange = selectedRange
        self.lineNumber = lineNumber
    }
}

enum FindReplaceAction {
    case findNext
    case findPrevious
    case replaceCurrent
    case replaceAll
}

struct FindReplaceActionRequest: Equatable {
    let id: UUID
    let action: FindReplaceAction

    init(action: FindReplaceAction) {
        self.id = UUID()
        self.action = action
    }
}

final class EditorContentSyncRequest {
    private var isResolved = false
    private let fallbackContent: String
    private let completion: (String) -> Void

    init(fallbackContent: String, completion: @escaping (String) -> Void) {
        self.fallbackContent = fallbackContent
        self.completion = completion
    }

    func resolve(with content: String? = nil) {
        guard !isResolved else { return }
        isResolved = true
        completion(content ?? fallbackContent)
    }
}

class AppState: ObservableObject {
    static let shared = AppState()

    // MARK: - UI State
    @Published var showSettings = false
    @Published var sidebarVisibility: NavigationSplitViewVisibility = .automatic
    @Published var preferredColorScheme: ColorScheme? = nil

    // MARK: - Theme
    @Published var theme: Theme {
        didSet {
            theme.save()
            if preferredColorScheme != theme.colorScheme {
                preferredColorScheme = theme.colorScheme
            }
            updateEffectiveEditorFontSize()
        }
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
    @Published var openTabs: [OpenTab] = [] {
        didSet {
            guard !isLoadingPersistedState else { return }
            persistTabSessionIfNeeded()
        }
    }
    @Published var activeTabId: UUID? {
        didSet {
            guard !isLoadingPersistedState else { return }
            persistTabSessionIfNeeded()
        }
    }

    // MARK: - Sorting
    @Published var sortOrder: FileSortOrder = .name

    // MARK: - Editor State
    @Published var formattingAction: MarkdownFormatting?
    @Published var zoomLevel: CGFloat = 1.0 {
        didSet { updateEffectiveEditorFontSize() }
    }
    @Published var effectiveEditorFontSize: CGFloat = 14
    @Published var focusMode: Bool = false
    @Published var recentFiles: [URL] = []
    @Published var pendingEditorFocus: EditorFocusRequest?
    @Published var isFindBarVisible: Bool = false
    @Published var isReplaceBarVisible: Bool = false
    @Published var findQuery: String = ""
    @Published var replaceQuery: String = ""
    @Published var isFindCaseSensitive: Bool = false
    @Published var findMatchCount: Int = 0
    @Published var currentFindMatchIndex: Int = 0
    @Published var findActionRequest: FindReplaceActionRequest?
    @Published var activeEditorMode: Int = 0

    // MARK: - General Settings
    @Published var autoSaveOnSwitch: Bool = true {
        didSet {
            guard !isLoadingPersistedState else { return }
            saveGeneralSettings()
        }
    }
    @Published var confirmCloseEditedTab: Bool = false {
        didSet {
            guard !isLoadingPersistedState else { return }
            saveGeneralSettings()
        }
    }
    @Published var restoreTabsOnLaunch: Bool = false {
        didSet {
            guard !isLoadingPersistedState else { return }
            saveGeneralSettings()
            if restoreTabsOnLaunch {
                persistTabSessionIfNeeded()
            } else {
                UserDefaults.standard.removeObject(forKey: Self.savedTabPathsKey)
                UserDefaults.standard.removeObject(forKey: Self.savedActiveTabPathKey)
            }
        }
    }
    @Published var defaultEditorMode: Int = 0 {
        didSet {
            guard !isLoadingPersistedState else { return }
            saveGeneralSettings()
        }
    }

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

    func presentFindReplace(showReplace: Bool) {
        guard let selectedFile, !selectedFile.isDirectory else { return }
        isFindBarVisible = true
        isReplaceBarVisible = showReplace
        if findQuery.isEmpty {
            updateFindResults(totalMatches: 0, currentMatch: 0)
        }
    }

    func dismissFindReplace() {
        isFindBarVisible = false
        isReplaceBarVisible = false
        findActionRequest = nil
        updateFindResults(totalMatches: 0, currentMatch: 0)
    }

    func requestFindAction(_ action: FindReplaceAction) {
        findActionRequest = FindReplaceActionRequest(action: action)
    }

    func updateFindResults(totalMatches: Int, currentMatch: Int) {
        DispatchQueue.main.async {
            self.findMatchCount = totalMatches
            self.currentFindMatchIndex = currentMatch
        }
    }

    private var cancellables = Set<AnyCancellable>()
    private let defaultRoot = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Documents/mde-notes")
    private var pendingProgrammaticContentSnapshot: String?
    private var isLoadingPersistedState = false
    private var hasRestoredTabSession = false
    private var savedTabURLsToRestore: [URL] = []
    private var savedActiveTabURLToRestore: URL?

    private static let recentFilesKey = "recentFiles"
    private static let autoSaveOnSwitchKey = "autoSaveOnSwitch"
    private static let confirmCloseEditedTabKey = "confirmCloseEditedTab"
    private static let restoreTabsOnLaunchKey = "restoreTabsOnLaunch"
    private static let defaultEditorModeKey = "defaultEditorMode"
    private static let savedTabPathsKey = "savedOpenTabs"
    private static let savedActiveTabPathKey = "savedActiveTab"

    private static var workspacesURL: URL {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mde-workspaces.json")
        }
        let dir = appSupport.appendingPathComponent("mde")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("workspaces.json")
    }

    init() {
        self.theme = Theme.load()
        self.preferredColorScheme = self.theme.colorScheme
        self.effectiveEditorFontSize = self.theme.editorFontSize * self.zoomLevel
        loadWorkspaceFolders()
        isLoadingPersistedState = true
        loadGeneralSettings()
        loadRecentFiles()
        loadSavedTabSession()
        isLoadingPersistedState = false
        activeEditorMode = defaultEditorMode

        $currentContent
            .dropFirst()
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] content in
                guard let self = self else { return }
                if self.pendingProgrammaticContentSnapshot == content {
                    self.pendingProgrammaticContentSnapshot = nil
                    return
                }
                self.isEdited = true
                self.captureActiveTabState(markEdited: true)
            }
            .store(in: &cancellables)
    }

    private func updateEffectiveEditorFontSize() {
        effectiveEditorFontSize = theme.editorFontSize * zoomLevel
    }

    private func showErrorAlert(title: String, error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    private func backupURL(for fileURL: URL) -> URL {
        fileURL
            .deletingLastPathComponent()
            .appendingPathComponent(".\(fileURL.lastPathComponent).mde-backup")
    }

    private func writeContentWithBackup(_ content: String, to fileURL: URL) throws {
        let fm = FileManager.default
        let backupFileURL = backupURL(for: fileURL)

        if fm.fileExists(atPath: backupFileURL.path) {
            try fm.removeItem(at: backupFileURL)
        }

        try content.write(to: backupFileURL, atomically: true, encoding: .utf8)

        if fm.fileExists(atPath: fileURL.path) {
            _ = try fm.replaceItemAt(fileURL, withItemAt: backupFileURL)
        } else {
            try fm.moveItem(at: backupFileURL, to: fileURL)
        }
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

    private func loadRecentFiles() {
        let paths = UserDefaults.standard.stringArray(forKey: Self.recentFilesKey) ?? []
        recentFiles = paths
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func saveRecentFiles() {
        let paths = Array(recentFiles.prefix(10)).map(\.path)
        UserDefaults.standard.set(paths, forKey: Self.recentFilesKey)
    }

    func recordRecentFile(_ url: URL) {
        recentFiles.removeAll { $0.path == url.path }
        recentFiles.insert(url, at: 0)
        recentFiles = Array(recentFiles.prefix(10))
        saveRecentFiles()
    }

    func removeRecentFile(_ url: URL) {
        recentFiles.removeAll { $0.path == url.path }
        saveRecentFiles()
    }

    private func loadGeneralSettings() {
        let defaults = UserDefaults.standard
        autoSaveOnSwitch = defaults.object(forKey: Self.autoSaveOnSwitchKey) as? Bool ?? true
        confirmCloseEditedTab = defaults.object(forKey: Self.confirmCloseEditedTabKey) as? Bool ?? false
        restoreTabsOnLaunch = defaults.object(forKey: Self.restoreTabsOnLaunchKey) as? Bool ?? false
        defaultEditorMode = defaults.object(forKey: Self.defaultEditorModeKey) as? Int ?? 0
    }

    private func saveGeneralSettings() {
        let defaults = UserDefaults.standard
        defaults.set(autoSaveOnSwitch, forKey: Self.autoSaveOnSwitchKey)
        defaults.set(confirmCloseEditedTab, forKey: Self.confirmCloseEditedTabKey)
        defaults.set(restoreTabsOnLaunch, forKey: Self.restoreTabsOnLaunchKey)
        defaults.set(defaultEditorMode, forKey: Self.defaultEditorModeKey)
    }

    private func loadSavedTabSession() {
        guard restoreTabsOnLaunch else { return }
        let defaults = UserDefaults.standard
        savedTabURLsToRestore = (defaults.stringArray(forKey: Self.savedTabPathsKey) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        if let activePath = defaults.string(forKey: Self.savedActiveTabPathKey) {
            let activeURL = URL(fileURLWithPath: activePath)
            if FileManager.default.fileExists(atPath: activeURL.path) {
                savedActiveTabURLToRestore = activeURL
            }
        }
    }

    private func persistTabSessionIfNeeded() {
        guard restoreTabsOnLaunch else { return }
        let defaults = UserDefaults.standard
        defaults.set(openTabs.map { $0.file.url.path }, forKey: Self.savedTabPathsKey)
        let activePath = openTabs.first(where: { $0.id == activeTabId })?.file.url.path
        defaults.set(activePath, forKey: Self.savedActiveTabPathKey)
    }

    private func restoreTabSessionIfNeeded() {
        guard restoreTabsOnLaunch, !hasRestoredTabSession else { return }
        hasRestoredTabSession = true
        guard !savedTabURLsToRestore.isEmpty else { return }

        let urlsToRestore = savedTabURLsToRestore
        let activeURL = savedActiveTabURLToRestore
        savedTabURLsToRestore = []
        savedActiveTabURLToRestore = nil

        for url in urlsToRestore where FileManager.default.fileExists(atPath: url.path) {
            let directory = url.deletingLastPathComponent()
            if rootDirectory == nil {
                rootDirectory = directory
            }
            addWorkspaceFolder(directory)
            openInTab(FileItem(url: url, isDirectory: false, children: nil), prepareCurrentTab: false)
        }

        if let activeURL,
           let tab = openTabs.first(where: { $0.file.url == activeURL }) {
            activateTab(tab)
        }
    }

    private func setCurrentDocumentContent(_ content: String, isEdited: Bool) {
        pendingProgrammaticContentSnapshot = content
        currentContent = content
        self.isEdited = isEdited
    }

    private func captureActiveTabState(markEdited: Bool? = nil) {
        guard let idx = openTabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        openTabs[idx].content = currentContent
        openTabs[idx].isEdited = markEdited ?? isEdited
    }

    private func activateTab(_ tab: OpenTab) {
        activeTabId = tab.id
        selectedFile = tab.file
        setCurrentDocumentContent(tab.content, isEdited: tab.isEdited)
    }

    private func prepareForDocumentTransition(_ completion: @escaping () -> Void) {
        captureActiveTabState()
        guard autoSaveOnSwitch, isEdited else {
            completion()
            return
        }
        saveCurrentFile(completion: completion)
    }

    func openRecentFile(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            removeRecentFile(url)
            return
        }

        let directory = url.deletingLastPathComponent()
        rootDirectory = directory
        addWorkspaceFolder(directory)
        refreshAllFolderTrees()
        refreshFileTree()

        if let file = findFileInFolderTrees(url: url) ?? findFileItem(url: url, in: fileTree) {
            selectFile(file)
        } else {
            openInTab(FileItem(url: url, isDirectory: false, children: nil))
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
                var children = items[i].children!
                if toggleExpanded(url: url, in: &children) {
                    items[i].children = children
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
        restoreTabSessionIfNeeded()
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
        guard !file.isDirectory else {
            selectedFile = file
            return
        }

        prepareForDocumentTransition { [weak self] in
            self?.openInTab(file, prepareCurrentTab: false)
        }
    }

    func openFile(at url: URL) {
        if let file = fileItem(for: url) {
            selectFile(file)
            return
        }

        refreshFileTree()
        refreshAllFolderTrees()

        if let file = fileItem(for: url) {
            selectFile(file)
        }
    }

    func revealSearchResult(fileURL: URL, selectedRange: NSRange, lineNumber: Int) {
        openFile(at: fileURL)
        let request = EditorFocusRequest(
            fileURL: fileURL,
            selectedRange: selectedRange,
            lineNumber: lineNumber
        )
        DispatchQueue.main.async { [weak self] in
            self?.pendingEditorFocus = request
        }
    }

    // MARK: - Tab Management

    func openInTab(_ file: FileItem, prepareCurrentTab: Bool = true) {
        let openAction = { [weak self] in
            guard let self = self else { return }
            self.recordRecentFile(file.url)
            if let existingTab = self.openTabs.first(where: { $0.file.url == file.url }) {
                self.activateTab(existingTab)
            } else {
                let content = (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
                let tab = OpenTab(file: file, content: content)
                self.openTabs.append(tab)
                self.activateTab(tab)
            }
            self.selectedFile = file
        }

        if prepareCurrentTab {
            prepareForDocumentTransition(openAction)
        } else {
            openAction()
        }
    }

    func closeTab(_ tab: OpenTab) {
        if tab.id == activeTabId {
            syncEditorContent { [weak self] syncedContent in
                self?.performCloseTab(tab, synchronizedContent: syncedContent)
            }
        } else {
            performCloseTab(tab)
        }
    }

    private func performCloseTab(_ tab: OpenTab, synchronizedContent: String? = nil) {
        var updatedTab = tab
        if tab.id == activeTabId, let synchronizedContent {
            updatedTab.content = synchronizedContent
            updatedTab.isEdited = isEdited
        }

        if updatedTab.isEdited {
            let contentToSave = updatedTab.content
            if confirmCloseEditedTab {
                let alert = NSAlert()
                alert.messageText = "Close edited tab?"
                alert.informativeText = "Do you want to save changes to \(updatedTab.file.name)?"
                alert.addButton(withTitle: "Save")
                alert.addButton(withTitle: "Don't Save")
                alert.addButton(withTitle: "Cancel")
                switch alert.runModal() {
                case .alertFirstButtonReturn:
                    do {
                        try writeContentWithBackup(contentToSave, to: updatedTab.file.url)
                    } catch {
                        showErrorAlert(title: "Save Failed", error: error)
                        return
                    }
                case .alertSecondButtonReturn:
                    break
                default:
                    return
                }
            } else {
                do {
                    try writeContentWithBackup(contentToSave, to: updatedTab.file.url)
                } catch {
                    showErrorAlert(title: "Save Failed", error: error)
                    return
                }
            }
        }

        openTabs.removeAll { $0.id == tab.id }
        if activeTabId == tab.id {
            if let lastTab = openTabs.last {
                activateTab(lastTab)
            } else {
                activeTabId = nil
                selectedFile = nil
                setCurrentDocumentContent("", isEdited: false)
            }
        }
    }

    func switchToTab(_ tab: OpenTab) {
        guard tab.id != activeTabId else { return }
        prepareForDocumentTransition { [weak self] in
            self?.activateTab(tab)
        }
    }

    func syncEditorContent(completion: @escaping (String) -> Void) {
        guard activeEditorMode == 0 else {
            completion(currentContent)
            return
        }

        let request = EditorContentSyncRequest(fallbackContent: currentContent, completion: completion)
        NotificationCenter.default.post(name: .mdeFlushContent, object: request)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            request.resolve(with: self?.currentContent)
        }
    }

    func saveCurrentFile(completion: (() -> Void)? = nil) {
        guard let file = selectedFile, !file.isDirectory else {
            completion?()
            return
        }
        let fileToSave = file
        let activeTabIdAtSave = activeTabId
        syncEditorContent { [weak self, fileToSave, activeTabIdAtSave] syncedContent in
            guard let self = self else { return }
            do {
                try self.writeContentWithBackup(syncedContent, to: fileToSave.url)
                if self.selectedFile?.url == fileToSave.url {
                    self.setCurrentDocumentContent(syncedContent, isEdited: false)
                }
                if let idx = self.openTabs.firstIndex(where: { $0.id == activeTabIdAtSave }) {
                    self.openTabs[idx].content = syncedContent
                    self.openTabs[idx].isEdited = false
                }
                completion?()
            } catch {
                self.showErrorAlert(title: "Save Failed", error: error)
                completion?()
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

        do {
            try "".write(to: url, atomically: true, encoding: .utf8)
            refreshFileTree()
            refreshFolderTree(for: directory)
            if let newFile = findFileItem(url: url, in: fileTree) ?? findFileInFolderTrees(url: url) {
                selectFile(newFile)
            }
        } catch {
            showErrorAlert(title: "Create Failed", error: error)
        }
    }

    func fileItem(for url: URL) -> FileItem? {
        if let found = findFileItem(url: url, in: fileTree) {
            return found
        }
        return findFileInFolderTrees(url: url)
    }

    func findFileInFolderTrees(url: URL) -> FileItem? {
        for (_, items) in folderFileTrees {
            if let found = findFileItem(url: url, in: items) { return found }
        }
        return nil
    }

    func findFileItem(url: URL, in items: [FileItem]) -> FileItem? {
        for item in items {
            if item.url == url { return item }
            if let children = item.children, let found = findFileItem(url: url, in: children) {
                return found
            }
        }
        return nil
    }

    func updateTabFile(_ tab: OpenTab, newFile: FileItem) {
        if let index = openTabs.firstIndex(where: { $0.id == tab.id }) {
            openTabs[index] = OpenTab(file: newFile, content: openTabs[index].content)
            if activeTabId == tab.id {
                selectFile(newFile)
            }
        }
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
        removeRecentFile(file.url)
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

        do {
            try FileManager.default.moveItem(at: file.url, to: destination)
            refreshFileTree()
            refreshAllFolderTrees()
        } catch {
            showErrorAlert(title: "Move Failed", error: error)
        }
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
