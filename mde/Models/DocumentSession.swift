import Foundation
import CryptoKit

struct DocumentSession {
    enum Change: Equatable {
        case unchanged, externalOnly, localOnly, conflict
    }

    let fileURL: URL
    var baseContent: String
    var localContent: String
    var diskContent: String
    var reviewedContent: String?
    var encoding: String.Encoding

    init(fileURL: URL, baseContent: String, localContent: String? = nil,
         diskContent: String? = nil, reviewedContent: String? = nil,
         encoding: String.Encoding = .utf8) {
        self.fileURL = fileURL
        self.baseContent = baseContent
        self.localContent = localContent ?? baseContent
        self.diskContent = diskContent ?? baseContent
        self.reviewedContent = reviewedContent
        self.encoding = encoding
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hash(_ content: String) -> String { hash(Data(content.utf8)) }

    var change: Change {
        let localChanged = localContent != baseContent
        let diskChanged = diskContent != baseContent
        switch (localChanged, diskChanged) {
        case (false, false): return .unchanged
        case (false, true): return .externalOnly
        case (true, false): return .localOnly
        case (true, true): return localContent == diskContent ? .unchanged : .conflict
        }
    }

    // Pass a freshly read disk value immediately before saving. A missing or
    // unreadable file must not be treated as permission to overwrite it.
    func canSave(currentDiskContent: String?) -> Bool {
        guard let current = currentDiskContent else { return false }
        return current == baseContent || current == localContent
    }
}
