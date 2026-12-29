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
    var encoding: String.Encoding

    init(file: FileItem, content: String = "", encoding: String.Encoding = .utf8) {
        self.id = UUID()
        self.file = file
        self.content = content
        self.isEdited = false
        self.encoding = encoding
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
    @Published var externalChangeNotice: String?
    @Published var conflictFileURL: URL?
    @Published var showReview = false
    @Published var reviewBaselineKind: String?

    // MARK: - Tabs
    @Published var openTabs: [OpenTab] = [] {
        didSet {
            reconcileSessions()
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

    private var sessions: [UUID: DocumentSession] = [:]
    private var watchers: [UUID: FileWatcher] = [:]
    private var savedHashes: [UUID: String] = [:]
    private let recoveryHistory = RecoveryHistory()
    private let reviewBaseline = ReviewBaseline()
    private let gitHeadProvider = GitHeadProvider()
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
                guard let self = self, self.currentContent == content else { return }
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

    private func temporaryWriteURL(for fileURL: URL) -> URL {
        fileURL
            .deletingLastPathComponent()
            .appendingPathComponent(".\(fileURL.lastPathComponent).mde-write-\(UUID().uuidString)")
    }

    private func writeContentWithBackup(_ content: String, to fileURL: URL, encoding: String.Encoding = .utf8) throws {
        let fm = FileManager.default
        let backupFileURL = backupURL(for: fileURL)
        let writeFileURL = temporaryWriteURL(for: fileURL)

        if fm.fileExists(atPath: backupFileURL.path) {
            try fm.removeItem(at: backupFileURL)
        }

        if fm.fileExists(atPath: fileURL.path) {
            try fm.copyItem(at: fileURL, to: backupFileURL)
        }

        do {
            try content.write(to: writeFileURL, atomically: true, encoding: encoding)
        } catch {
            try? fm.removeItem(at: writeFileURL)
            throw error
        }

        if fm.fileExists(atPath: fileURL.path) {
            _ = try fm.replaceItemAt(fileURL, withItemAt: writeFileURL)
        } else {
            try fm.moveItem(at: writeFileURL, to: fileURL)
        }
    }

    // Foundation may strip a UTF-8 BOM while decoding; keep it as U+FEFF in
    // the content so saving writes the BOM back and disk comparisons agree.
    private func decodePreservingBOM(_ data: Data, encoding: String.Encoding) -> String? {
        guard var content = String(data: data, encoding: encoding) else { return nil }
        if encoding == .utf8, data.starts(with: [0xEF, 0xBB, 0xBF]), !content.hasPrefix("\u{FEFF}") {
            content = "\u{FEFF}" + content
        }
        return content
    }

    private func readDiskContent(at fileURL: URL, encoding: String.Encoding) -> String? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return decodePreservingBOM(data, encoding: encoding)
    }

    private func readEditableTextFile(at fileURL: URL) throws -> (content: String, encoding: String.Encoding) {
        if let content = readDiskContent(at: fileURL, encoding: .utf8) {
            return (content, .utf8)
        }

        var detectedEncoding = String.Encoding.utf8
        let content = try String(contentsOf: fileURL, usedEncoding: &detectedEncoding)
        return (content, detectedEncoding)
    }

    private func reconcileSessions() {
        let ids = Set(openTabs.map { $0.id })
        for id in Array(sessions.keys) where !ids.contains(id) {
            watchers.removeValue(forKey: id)?.stop()
            sessions.removeValue(forKey: id)
            savedHashes.removeValue(forKey: id)
        }
        for tab in openTabs {
            if let existing = sessions[tab.id], existing.fileURL == tab.file.url {
                sessions[tab.id]?.localContent = tab.content
                continue
            }
            let previous = sessions[tab.id]
            watchers.removeValue(forKey: tab.id)?.stop()
            sessions[tab.id] = DocumentSession(fileURL: tab.file.url,
                baseContent: previous?.baseContent ?? tab.content, localContent: tab.content,
                diskContent: previous?.diskContent ?? tab.content, encoding: tab.encoding)
            if previous == nil {
                do { try reviewBaseline.update(tab.content, for: tab.file.url, kind: .lastOpened) }
                catch { NSLog("Review baseline: %@", error.localizedDescription) }
            }
            let id = tab.id
            let watcher = FileWatcher(url: tab.file.url) { [weak self] in
                DispatchQueue.main.async { self?.handleExternalChange(tabID: id) }
            }
            watchers[id] = watcher
            watcher.start()
        }
    }

    private var editorHasMarkedText: Bool {
        (windowRef?.firstResponder as? NSTextView)?.hasMarkedText() == true
    }

    private func handleExternalChange(tabID: UUID) {
        guard let index = openTabs.firstIndex(where: { $0.id == tabID }),
              var session = sessions[tabID] else { return }
        let url = session.fileURL
        guard let data = try? Data(contentsOf: url),
              let disk = decodePreservingBOM(data, encoding: session.encoding) else {
            conflictFileURL = url
            return
        }
        if FileWatcher.isOwnSave(diskData: data, savedHash: savedHashes[tabID]) {
            savedHashes.removeValue(forKey: tabID)
            return
        }
        savedHashes.removeValue(forKey: tabID)
        guard disk != session.baseContent else { return }
        let local = activeTabId == tabID ? currentContent : openTabs[index].content
        session.localContent = local
        session.diskContent = disk
        sessions[tabID] = session
        if local != session.baseContent || openTabs[index].isEdited ||
            (activeTabId == tabID && (isEdited || editorHasMarkedText)) {
            conflictFileURL = url
            return
        }
        session.baseContent = disk
        session.localContent = disk
        sessions[tabID] = session
        openTabs[index].content = disk
        openTabs[index].isEdited = false
        if activeTabId == tabID { setCurrentDocumentContent(disk, isEdited: false) }
        if conflictFileURL == url { conflictFileURL = nil }
        externalChangeNotice = "\(url.lastPathComponent) was updated from disk."
    }

    @discardableResult
    private func saveTab(_ tab: OpenTab) -> Bool {
        guard var session = sessions[tab.id] else { return false }
        session.localContent = tab.content
        let disk = readDiskContent(at: tab.file.url, encoding: session.encoding)
        if !session.canSave(currentDiskContent: disk) {
            conflictFileURL = tab.file.url
            let alert = NSAlert()
            alert.messageText = "File changed on disk"
            alert.informativeText = "Choose how to resolve the changes to \(tab.file.name)."
            alert.addButton(withTitle: "Compare")
            alert.addButton(withTitle: "Save a Copy")
            alert.addButton(withTitle: "Use Disk Version")
            alert.addButton(withTitle: "Overwrite")
            alert.addButton(withTitle: "Cancel")
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                let comparison = NSAlert()
                comparison.messageText = "Disk and local changes"
                comparison.informativeText = disk.map { "Disk:\n\($0)\n\nLocal:\n\(tab.content)" } ?? "The disk version cannot be read."
                comparison.runModal()
                return false
            case .alertSecondButtonReturn:
                let panel = NSSavePanel()
                panel.nameFieldStringValue = tab.file.name
                guard panel.runModal() == .OK, let url = panel.url,
                      url.standardizedFileURL != tab.file.url.standardizedFileURL else { return false }
                do { try tab.content.write(to: url, atomically: true, encoding: session.encoding) }
                catch { showErrorAlert(title: "Save Copy Failed", error: error) }
                return false
            case .alertThirdButtonReturn:
                guard let disk = disk,
                      readDiskContent(at: tab.file.url, encoding: session.encoding) == disk,
                      let idx = openTabs.firstIndex(where: { $0.id == tab.id }) else { return false }
                session.baseContent = disk; session.localContent = disk; session.diskContent = disk
                sessions[tab.id] = session
                openTabs[idx].content = disk; openTabs[idx].isEdited = false
                if activeTabId == tab.id { setCurrentDocumentContent(disk, isEdited: false) }
                conflictFileURL = nil
                return true
            case NSApplication.ModalResponse(rawValue: 1003): break
            default: return false
            }
        }
        do {
            // The conflict dialog may have been open while another writer changed the file.
            let latestDisk = readDiskContent(at: tab.file.url, encoding: session.encoding)
            guard latestDisk == disk else {
                conflictFileURL = tab.file.url
                externalChangeNotice = "\(tab.file.name) changed again. Save again to resolve it."
                return false
            }
            // Record the actual pre-save version before replacing it.
            if let disk = latestDisk { try recoveryHistory.save(disk, for: tab.file.url) }
            try writeContentWithBackup(tab.content, to: tab.file.url, encoding: session.encoding)
            if let data = tab.content.data(using: session.encoding) { savedHashes[tab.id] = DocumentSession.hash(data) }
            session.baseContent = tab.content; session.localContent = tab.content; session.diskContent = tab.content
            sessions[tab.id] = session
            if let idx = openTabs.firstIndex(where: { $0.id == tab.id }) {
                openTabs[idx].content = tab.content
                openTabs[idx].isEdited = false
            }
            if activeTabId == tab.id { setCurrentDocumentContent(tab.content, isEdited: false) }
            if conflictFileURL == tab.file.url { conflictFileURL = nil }
            return true
        } catch {
            showErrorAlert(title: "Save Failed", error: error)
            return false
        }
    }

    private func saveActiveTabContent(_ content: String, file: FileItem, activeTabIdAtSave: UUID?) -> Bool {
        guard var tab = openTabs.first(where: { $0.id == activeTabIdAtSave && $0.file.url == file.url }) else { return false }
        tab.content = content
        return saveTab(tab)
    }

    func reviewChanges(for fileURL: URL) -> (baselineKind: String?, changes: [ParagraphDiff.Change]) {
        guard let tab = openTabs.first(where: { $0.file.url == fileURL }) else { return (nil, []) }
        let content = tab.id == activeTabId ? currentContent : tab.content
        for kind in [ReviewBaseline.Kind.lastReviewed, .lastOpened] {
            if let snapshot = try? reviewBaseline.load(for: fileURL, kind: kind) {
                return (kind.rawValue, ParagraphDiff.compare(old: snapshot.content, new: content))
            }
        }
        if let data = gitHeadProvider.content(for: fileURL), let baseline = String(data: data, encoding: tab.encoding) {
            return (ReviewBaseline.Kind.gitHead.rawValue, ParagraphDiff.compare(old: baseline, new: content))
        }
        return (nil, [])
    }

    func markReviewed() {
        guard let url = selectedFile?.url else { return }
        syncEditorContent { [weak self] content in
            guard let self = self else { return }
            do {
                try self.reviewBaseline.update(content, for: url, kind: .lastReviewed)
                self.reviewBaselineKind = ReviewBaseline.Kind.lastReviewed.rawValue
            } catch { self.showErrorAlert(title: "Review Failed", error: error) }
        }
    }

    func restoreParagraph(_ change: ParagraphDiff.Change) {
        guard let new = change.new?.text else {
            // A deleted block has no current range. Insert only when a unique
            // neighboring baseline block gives an unambiguous anchor.
            guard let old = change.old, let url = selectedFile?.url else { return }
            let baseline: String?
            if let snapshot = try? reviewBaseline.load(for: url, kind: .lastReviewed) { baseline = snapshot.content }
            else if let snapshot = try? reviewBaseline.load(for: url, kind: .lastOpened) { baseline = snapshot.content }
            else if let data = gitHeadProvider.content(for: url), let tab = openTabs.first(where: { $0.file.url == url }) { baseline = String(data: data, encoding: tab.encoding) }
            else { baseline = nil }
            guard let baseline = baseline else { return }
            let blocks = ParagraphDiff.blocks(baseline)
            let matches = blocks.indices.filter { blocks[$0] == old }
            guard matches.count == 1, let index = matches.first else { return }
            let text = currentContent as NSString
            let currentBlocks = ParagraphDiff.blocks(currentContent)
            func uniqueRange(_ block: ParagraphDiff.Block) -> NSRange? {
                guard currentBlocks.filter({ $0 == block }).count == 1 else { return nil }
                let range = text.range(of: block.text)
                guard range.location != NSNotFound,
                      text.range(of: block.text, options: [], range: NSRange(location: range.upperBound, length: text.length - range.upperBound)).location == NSNotFound else { return nil }
                return range
            }
            if index + 1 < blocks.count, let range = uniqueRange(blocks[index + 1]) {
                replaceContentWithUndo(text.replacingCharacters(in: NSRange(location: range.location, length: 0), with: old.text + "\n\n"))
            } else if index > 0, let range = uniqueRange(blocks[index - 1]) {
                replaceContentWithUndo(text.replacingCharacters(in: NSRange(location: range.upperBound, length: 0), with: "\n\n" + old.text))
            } else if blocks.count == 1 && currentContent.isEmpty {
                replaceContentWithUndo(old.text)
            }
            return
        }
        let text = currentContent as NSString
        let range = text.range(of: new)
        guard range.location != NSNotFound,
              text.range(of: new, options: [], range: NSRange(location: range.upperBound, length: text.length - range.upperBound)).location == NSNotFound,
              ParagraphDiff.blocks(currentContent).contains(where: { $0 == change.new }) else { return }
        let restored = text.replacingCharacters(in: range, with: change.old?.text ?? "")
        replaceContentWithUndo(restored)
    }

    private func replaceContentWithUndo(_ content: String) {
        let previous = currentContent
        let tabID = activeTabId
        windowRef?.undoManager?.registerUndo(withTarget: self) { target in
            guard target.activeTabId == tabID else { return }
            target.replaceContentWithUndo(previous)
        }
        windowRef?.undoManager?.setActionName("Restore Paragraph")
        currentContent = content
        isEdited = true
        captureActiveTabState(markEdited: true)
    }

    func saveAllEditedTabs(completion: @escaping (Bool) -> Void) {
        syncEditorContent { [weak self] syncedContent in
            guard let self = self else { return }
            self.captureActiveTabState()
            if let idx = self.openTabs.firstIndex(where: { $0.id == self.activeTabId }) {
                self.openTabs[idx].content = syncedContent
                self.openTabs[idx].isEdited = self.isEdited || syncedContent != self.sessions[self.openTabs[idx].id]?.baseContent
            }

            for tab in self.openTabs where tab.isEdited {
                guard self.saveTab(tab) else {
                    completion(false)
                    return
                }
            }
            completion(true)
        }
    }

    private func askToSaveEditedTab(_ tab: OpenTab) -> Bool {
        guard tab.isEdited else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes?"
        alert.informativeText = "Do you want to save changes to \(tab.file.name)?"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            return saveTab(tab)
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    private func replaceOpenTabFile(oldURL: URL, newFile: FileItem) {
        for idx in openTabs.indices where openTabs[idx].file.url == oldURL {
            openTabs[idx].file = newFile
        }
        if selectedFile?.url == oldURL {
            selectedFile = newFile
        }
    }

    private func openTabs(for file: FileItem) -> [OpenTab] {
        openTabs.filter { $0.file.url == file.url }
    }

    private func readEditableTextFileOrAlert(at fileURL: URL) -> (content: String, encoding: String.Encoding)? {
        do {
            return try readEditableTextFile(at: fileURL)
        } catch {
            showErrorAlert(title: "Open Failed", error: error)
            return nil
        }
    }

    private func writeEmptyFile(at url: URL) throws {
        try "".write(to: url, atomically: true, encoding: .utf8)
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
        openTabs[idx].isEdited = markEdited ?? (isEdited || currentContent != sessions[openTabs[idx].id]?.baseContent)
    }

    private func activateTab(_ tab: OpenTab) {
        // Callers may hold a stale value copy; the stored tab has the
        // captured content and edited state.
        let tab = openTabs.first(where: { $0.id == tab.id }) ?? tab
        activeTabId = tab.id
        selectedFile = tab.file
        setCurrentDocumentContent(tab.content, isEdited: tab.isEdited)
    }

    private func prepareForDocumentTransition(_ completion: @escaping () -> Void) {
        captureActiveTabState()
        guard autoSaveOnSwitch, openTabs.first(where: { $0.id == activeTabId })?.isEdited == true else {
            completion()
            return
        }
        saveCurrentFile { success in
            if success {
                completion()
            }
        }
    }

    func openRecentFile(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            removeRecentFile(url)
            return
        }

        openFile(at: url)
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
                if items[i].isDirectory && items[i].children == nil {
                    items[i].children = loadDirectory(at: items[i].url)
                }
                items[i].isExpanded.toggle()
                return true
            }
            if var children = items[i].children {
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

    private func workspaceContaining(_ fileURL: URL) -> URL? {
        let filePath = fileURL.standardizedFileURL.path
        return workspaceFolders
            .map { $0.url.standardizedFileURL }
            .first { workspaceURL in
                let workspacePath = workspaceURL.path
                return filePath == workspacePath || filePath.hasPrefix(workspacePath + "/")
            }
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

    private struct DirectoryEntry {
        let url: URL
        let isDirectory: Bool
        let creationDate: Date
        let fileSize: Int
    }

    private func loadDirectory(at url: URL) -> [FileItem] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let entries = contents.compactMap { url -> DirectoryEntry? in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .creationDateKey, .fileSizeKey])
            let isDirectory = values?.isDirectory ?? false
            if !isDirectory && !MarkdownFileSupport.isEditableTextFile(url) {
                return nil
            }
            return DirectoryEntry(
                url: url,
                isDirectory: isDirectory,
                creationDate: values?.creationDate ?? Date.distantPast,
                fileSize: values?.fileSize ?? 0
            )
        }

        return entries
            .sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory }

                switch sortOrder {
                case .name:
                    return a.url.lastPathComponent.localizedCaseInsensitiveCompare(b.url.lastPathComponent) == .orderedAscending
                case .dateCreated:
                    return a.creationDate > b.creationDate
                case .size:
                    return a.fileSize > b.fileSize
                }
            }
            .map { entry in
                FileItem(url: entry.url, isDirectory: entry.isDirectory, children: nil)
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
        let fileURL = url.standardizedFileURL
        guard MarkdownFileSupport.isEditableTextFile(fileURL) else { return }

        if let file = fileItem(for: fileURL) {
            selectFile(file)
            return
        }

        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let directory = fileURL.deletingLastPathComponent()
        let existingWorkspace = workspaceContaining(fileURL)
        if rootDirectory == nil {
            rootDirectory = existingWorkspace ?? directory
        }
        if existingWorkspace == nil {
            addWorkspaceFolder(directory)
        }
        openInTab(FileItem(url: fileURL, isDirectory: false, children: nil))
    }

    func openFiles(at urls: [URL]) {
        for url in urls {
            openFile(at: url)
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
                guard let loaded = self.readEditableTextFileOrAlert(at: file.url) else { return }
                let tab = OpenTab(file: file, content: loaded.content, encoding: loaded.encoding)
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
            updatedTab.isEdited = isEdited || synchronizedContent != sessions[tab.id]?.baseContent
        }

        if updatedTab.isEdited {
            if confirmCloseEditedTab {
                let alert = NSAlert()
                alert.messageText = "Close edited tab?"
                alert.informativeText = "Do you want to save changes to \(updatedTab.file.name)?"
                alert.addButton(withTitle: "Save")
                alert.addButton(withTitle: "Don't Save")
                alert.addButton(withTitle: "Cancel")
                switch alert.runModal() {
                case .alertFirstButtonReturn:
                    guard saveTab(updatedTab) else { return }
                case .alertSecondButtonReturn: break
                default: return
                }
            } else {
                guard saveTab(updatedTab) else { return }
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

    func saveCurrentFile(completion: ((Bool) -> Void)? = nil) {
        guard let file = selectedFile, !file.isDirectory else {
            completion?(true)
            return
        }
        let fileToSave = file
        let activeTabIdAtSave = activeTabId
        syncEditorContent { [weak self, fileToSave, activeTabIdAtSave] syncedContent in
            guard let self = self else { return }
            completion?(self.saveActiveTabContent(syncedContent, file: fileToSave, activeTabIdAtSave: activeTabIdAtSave))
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
            try writeEmptyFile(at: url)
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
            openTabs[index].file = newFile
            if activeTabId == tab.id {
                selectedFile = newFile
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
        let performDelete = { [weak self] (syncedContent: String?) in
            guard let self = self else { return }
            if let idx = self.openTabs.firstIndex(where: { $0.file.url == file.url && $0.id == self.activeTabId }),
               let syncedContent {
                self.openTabs[idx].content = syncedContent
                self.openTabs[idx].isEdited = self.isEdited
            }

            let editedTabs = self.openTabs(for: file).filter(\.isEdited)
            if !editedTabs.isEmpty {
                let alert = NSAlert()
                alert.messageText = "Delete edited file?"
                alert.informativeText = "\(file.name) has unsaved changes. Delete it and discard those changes?"
                alert.addButton(withTitle: "Delete")
                alert.addButton(withTitle: "Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }

            do {
                self.removeRecentFile(file.url)
                try FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
                self.openTabs.removeAll { $0.file.url == file.url }
                if self.selectedFile?.url == file.url {
                    if let lastTab = self.openTabs.last {
                        self.activateTab(lastTab)
                    } else {
                        self.activeTabId = nil
                        self.selectedFile = nil
                        self.setCurrentDocumentContent("", isEdited: false)
                    }
                }
                self.refreshFileTree()
                self.refreshAllFolderTrees()
            } catch {
                self.showErrorAlert(title: "Delete Failed", error: error)
            }
        }

        if selectedFile?.url == file.url {
            syncEditorContent { syncedContent in
                performDelete(syncedContent)
            }
        } else {
            performDelete(nil)
        }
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

        renameFile(file, to: newName)
    }

    func renameFile(_ file: FileItem, to newName: String) {
        let newURL = file.url.deletingLastPathComponent().appendingPathComponent(newName)
        let performRename = { [weak self] (syncedContent: String?) in
            guard let self = self else { return }
            if let idx = self.openTabs.firstIndex(where: { $0.file.url == file.url && $0.id == self.activeTabId }),
               let syncedContent {
                self.openTabs[idx].content = syncedContent
                self.openTabs[idx].isEdited = self.isEdited
            }

            do {
                try FileManager.default.moveItem(at: file.url, to: newURL)
                self.removeRecentFile(file.url)
                self.recordRecentFile(newURL)
                self.refreshFileTree()
                self.refreshAllFolderTrees()
                let newFile = self.findFileInFolderTrees(url: newURL)
                    ?? self.findFileItem(url: newURL, in: self.fileTree)
                    ?? FileItem(url: newURL, isDirectory: file.isDirectory, children: nil)
                self.replaceOpenTabFile(oldURL: file.url, newFile: newFile)
                if self.activeTabId == nil, let selected = self.selectedFile, selected.url == newURL {
                    self.selectedFile = newFile
                }
            } catch {
                self.showErrorAlert(title: "Rename Failed", error: error)
            }
        }

        if selectedFile?.url == file.url {
            syncEditorContent { syncedContent in
                performRename(syncedContent)
            }
        } else {
            performRename(nil)
        }
    }

    func moveFile(_ file: FileItem, to destinationDirectory: URL) {
        let destination = destinationDirectory.appendingPathComponent(file.url.lastPathComponent)
        guard file.url != destination else { return }

        let performMove = { [weak self] (syncedContent: String?) in
            guard let self = self else { return }
            if let idx = self.openTabs.firstIndex(where: { $0.file.url == file.url && $0.id == self.activeTabId }),
               let syncedContent {
                self.openTabs[idx].content = syncedContent
                self.openTabs[idx].isEdited = self.isEdited
            }

            do {
                try FileManager.default.moveItem(at: file.url, to: destination)
                self.removeRecentFile(file.url)
                self.recordRecentFile(destination)
                self.refreshFileTree()
                self.refreshAllFolderTrees()
                let newFile = self.findFileInFolderTrees(url: destination)
                    ?? self.findFileItem(url: destination, in: self.fileTree)
                    ?? FileItem(url: destination, isDirectory: file.isDirectory, children: nil)
                self.replaceOpenTabFile(oldURL: file.url, newFile: newFile)
            } catch {
                self.showErrorAlert(title: "Move Failed", error: error)
            }
        }

        if selectedFile?.url == file.url {
            syncEditorContent { syncedContent in
                performMove(syncedContent)
            }
        } else {
            performMove(nil)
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
