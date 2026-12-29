import Foundation

struct ReviewBaseline {
    enum Kind: String, Codable { case lastReviewed, lastOpened, gitHead }
    struct Snapshot: Codable, Equatable {
        let kind: Kind
        let content: String
        let date: Date
    }

    let rootURL: URL
    init(rootURL: URL? = nil) {
        self.rootURL = rootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("mde/ReviewBaselines", isDirectory: true)
    }

    private func url(for documentURL: URL, kind: Kind) -> URL {
        rootURL.appendingPathComponent(DocumentSession.hash(documentURL.standardizedFileURL.path), isDirectory: true)
            .appendingPathComponent(kind.rawValue + ".json")
    }

    func update(_ content: String, for documentURL: URL, kind: Kind, date: Date = Date()) throws {
        let destination = url(for: documentURL, kind: kind)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Snapshot(kind: kind, content: content, date: date)).write(to: destination, options: .atomic)
    }

    func load(for documentURL: URL, kind: Kind) throws -> Snapshot? {
        let source = url(for: documentURL, kind: kind)
        guard FileManager.default.fileExists(atPath: source.path) else { return nil }
        return try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: source))
    }
}
