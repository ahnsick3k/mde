import Foundation

struct RecoveryHistory {
    struct Entry: Codable, Equatable {
        let id: UUID
        let date: Date
        let content: String
    }

    let rootURL: URL
    var isEnabled: Bool
    private let fileManager = FileManager.default
    private let maxCount = 20
    private let maxAge: TimeInterval = 7 * 24 * 60 * 60

    init(rootURL: URL? = nil, isEnabled: Bool = true) {
        self.rootURL = rootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("mde/History", isDirectory: true)
        self.isEnabled = isEnabled
    }

    private func directory(for documentURL: URL) -> URL {
        rootURL.appendingPathComponent(DocumentSession.hash(documentURL.standardizedFileURL.path), isDirectory: true)
    }

    @discardableResult
    func save(_ content: String, for documentURL: URL, date: Date = Date()) throws -> Entry? {
        guard isEnabled else { return nil }
        let dir = directory(for: documentURL)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let entry = Entry(id: UUID(), date: date, content: content)
        let data = try JSONEncoder().encode(entry)
        try data.write(to: dir.appendingPathComponent(entry.id.uuidString + ".json"), options: .atomic)
        try cleanup(for: documentURL, now: date)
        return entry
    }

    func list(for documentURL: URL) throws -> [Entry] {
        guard isEnabled else { return [] }
        let dir = directory(for: documentURL)
        guard fileManager.fileExists(atPath: dir.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try JSONDecoder().decode(Entry.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }

    // Return the snapshot to the caller; restoring never overwrites the document.
    func restore(_ id: UUID, for documentURL: URL) throws -> String? {
        try list(for: documentURL).first { $0.id == id }?.content
    }

    func cleanup(for documentURL: URL, now: Date = Date()) throws {
        guard isEnabled else { return }
        let entries = try list(for: documentURL)
        for (index, entry) in entries.enumerated() where index >= maxCount || now.timeIntervalSince(entry.date) > maxAge {
            try fileManager.removeItem(at: directory(for: documentURL).appendingPathComponent(entry.id.uuidString + ".json"))
        }
    }
}
