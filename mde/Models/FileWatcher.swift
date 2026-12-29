import Foundation

final class FileWatcher {
    private let url: URL
    private let queue: DispatchQueue
    private let debounce: TimeInterval
    private let callback: () -> Void
    private var fileSource: DispatchSourceFileSystemObject?
    private var directorySource: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var running = false

    init(url: URL, debounce: TimeInterval = 0.2, queue: DispatchQueue = DispatchQueue(label: "mde.file-watcher"), callback: @escaping () -> Void) {
        self.url = url
        self.debounce = max(0, debounce)
        self.queue = queue
        self.callback = callback
    }

    static func isOwnSave(diskData: Data, savedHash: String?) -> Bool {
        guard let savedHash = savedHash else { return false }
        return DocumentSession.hash(diskData) == savedHash
    }

    func start() {
        queue.async { [weak self] in
            guard let self = self, !self.running else { return }
            self.running = true
            self.watchDirectory()
            self.watchFile()
        }
    }

    func stop() {
        queue.async { [weak self] in self?.stopWatching() }
    }

    private func stopWatching() {
        running = false
        pending?.cancel()
        pending = nil
        fileSource?.cancel()
        fileSource = nil
        directorySource?.cancel()
        directorySource = nil
    }

    private func watchFile() {
        guard running, fileSource == nil else { return }
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .extend, .attrib], queue: queue)
        source.setEventHandler { [weak self, weak source] in
            guard let self = self, let source = source else { return }
            let flags = source.data
            if flags.contains(.delete) || flags.contains(.rename) {
                self.fileSource?.cancel()
                self.fileSource = nil
                self.watchFile()
            }
            self.scheduleCallback()
        }
        source.setCancelHandler { close(descriptor) }
        fileSource = source
        source.resume()
    }

    private func watchDirectory() {
        let descriptor = open(url.deletingLastPathComponent().path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: queue)
        source.setEventHandler { [weak self] in
            guard let self = self else { return }
            // A directory event can mean atomic replacement. Reopen the path so
            // the watched inode always follows the current directory entry.
            self.fileSource?.cancel()
            self.fileSource = nil
            self.watchFile()
            self.scheduleCallback()
        }
        source.setCancelHandler { close(descriptor) }
        directorySource = source
        source.resume()
    }

    private func scheduleCallback() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.running else { return }
            self.watchFile()
            self.callback()
        }
        pending = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    deinit {
        pending?.cancel()
        fileSource?.cancel()
        directorySource?.cancel()
    }
}
