import Foundation

enum MarkdownFileSupport {
    static let markdownExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "rmd", "qmd"
    ]
    static let editableTextExtensions: Set<String> = markdownExtensions.union(["txt"])

    static func isMarkdownFile(_ url: URL) -> Bool {
        markdownExtensions.contains(url.pathExtension.lowercased())
    }

    static func isEditableTextFile(_ url: URL) -> Bool {
        editableTextExtensions.contains(url.pathExtension.lowercased())
    }
}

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

    var icon: HeroIconName {
        if isDirectory { return .folder }
        if MarkdownFileSupport.isMarkdownFile(url) { return .documentText }
        return .document
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(url)
        hasher.combine(isExpanded)
    }

    static func == (lhs: FileItem, rhs: FileItem) -> Bool {
        lhs.url == rhs.url && lhs.isExpanded == rhs.isExpanded && lhs.children?.count == rhs.children?.count
    }
}
