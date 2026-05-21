import Foundation

struct FileItem: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let isDirectory: Bool
    var children: [FileItem]?
    var isExpanded: Bool = false

    init(url: URL, isDirectory: Bool, children: [FileItem]?, isExpanded: Bool = false) {
        self.id = UUID()
        self.url = url
        self.isDirectory = isDirectory
        self.children = children
        self.isExpanded = isExpanded
    }

    var name: String { url.lastPathComponent }

    var icon: String {
        if isDirectory { return "folder.fill" }
        switch url.pathExtension.lowercased() {
        case "md", "markdown": return "doc.text"
        case "txt": return "doc.plaintext"
        default: return "doc"
        }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(url)
        hasher.combine(isExpanded)
    }

    static func == (lhs: FileItem, rhs: FileItem) -> Bool {
        lhs.url == rhs.url && lhs.isExpanded == rhs.isExpanded && lhs.children?.count == rhs.children?.count
    }
}
