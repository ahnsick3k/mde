import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Documents")
                    .font(.system(size: appState.theme.sidebarFontSize, weight: .semibold))
                    .lineLimit(1)
                Spacer()

                Menu {
                    ForEach(FileSortOrder.allCases, id: \.self) { order in
                        Button(action: { appState.setSortOrder(order) }) {
                            HStack {
                                Text(order.rawValue)
                                if appState.sortOrder == order {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 20)
                .help("Sort Files")

                Button(action: { appState.createNewFile() }) {
                    Image(systemName: "plus.square.on.square")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("New File")

                Button(action: { appState.openFolder() }) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("Add Folder")
            }
            .padding(.horizontal, 12)
            .frame(height: 38)

            Divider()

            // Content
            if appState.workspaceFolders.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    Text("No folders")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Button("Add Folder") {
                        appState.openFolder()
                    }
                    .buttonStyle(.link)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(appState.workspaceFolders) { folder in
                            WorkspaceFolderSection(folder: folder)
                        }
                    }
                }
            }

            // Outline panel
            if appState.selectedFile != nil && !appState.currentContent.isEmpty {
                Divider()
                OutlineView()
                    .frame(maxHeight: 200)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

// MARK: - Workspace Folder Section

struct WorkspaceFolderSection: View {
    @EnvironmentObject var appState: AppState
    let folder: WorkspaceFolder

    /// Flatten the tree into a list of (item, depth) pairs for display
    private func flattenedItems(_ items: [FileItem], depth: Int = 1) -> [(item: FileItem, depth: Int)] {
        var result: [(item: FileItem, depth: Int)] = []
        for item in items {
            result.append((item: item, depth: depth))
            if item.isDirectory && item.isExpanded, let children = item.children {
                result.append(contentsOf: flattenedItems(children, depth: depth + 1))
            }
        }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            // Workspace root folder header
            HStack(spacing: 8) {
                Image(systemName: folder.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 14)
                Image(systemName: "folder.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.accentColor)
                Text(folder.name)
                    .font(.system(size: appState.theme.sidebarFontSize + 1, weight: .bold))
                    .lineLimit(1)
                Spacer()
            }
            .frame(height: 44)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
            .onTapGesture {
                appState.toggleFolderExpanded(folder)
            }
            .contextMenu {
                Button("New File") {
                    appState.createNewFile(in: folder.url)
                }
                Button("Refresh") {
                    appState.refreshFolderTree(for: folder.url)
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder.url.path)
                }
                Divider()
                Button("Remove from Sidebar", role: .destructive) {
                    appState.removeWorkspaceFolder(folder)
                }
            }

            // Children - flattened for reliable SwiftUI updates
            if folder.isExpanded {
                let items = appState.folderFileTrees[folder.url] ?? []
                if items.isEmpty {
                    Text("Empty folder")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                } else {
                    let flattened = flattenedItems(items)
                    VStack(spacing: 0) {
                        ForEach(Array(flattened.enumerated()), id: \.element.item.id) { _, entry in
                            FileTreeRow(item: entry.item, folderURL: folder.url, depth: entry.depth)
                        }
                    }
                }
            }

            Divider()
                .padding(.top, 4)
        }
    }
}

// MARK: - File Tree Row

struct FileTreeRow: View {
    @EnvironmentObject var appState: AppState
    let item: FileItem
    let folderURL: URL
    var depth: Int = 0

    @State private var isHovered = false

    private var isSelected: Bool {
        appState.selectedFile?.url == item.url
    }

    var body: some View {
        // Row content
        HStack(spacing: 6) {
            if item.isDirectory {
                Image(systemName: item.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 10)
            }

            Image(systemName: item.icon)
                .font(.system(size: item.isDirectory ? 12 : 11))
                .foregroundColor(item.isDirectory ? .accentColor.opacity(0.7) : .secondary)

            Text(item.name)
                .lineLimit(1)
                .font(.system(size: appState.theme.sidebarFontSize))

            Spacer()
        }
        .frame(height: 28)
        .padding(.horizontal, 10)
        .padding(.leading, CGFloat(depth) * 12 + 20)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isSelected ? Color.accentColor.opacity(0.18)
                      : isHovered ? Color.primary.opacity(0.05)
                      : Color.clear)
                .padding(.horizontal, 4)
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            if item.isDirectory {
                appState.toggleFileItemExpanded(item)
            } else {
                appState.selectFile(item)
            }
        }
        .contextMenu {
            if item.isDirectory {
                Button("New File") {
                    appState.createNewFile(in: item.url)
                }
                Divider()
            }
            Button("Rename...") {
                appState.renameFile(item)
            }
            Button("Show in Finder") {
                NSWorkspace.shared.selectFile(item.url.path, inFileViewerRootedAtPath: "")
            }
            if !item.isDirectory {
                Divider()
                Button("Delete", role: .destructive) {
                    appState.deleteFile(item)
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider], targetDirectory: URL) -> Bool {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let data = data as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                let fileItem = FileItem(url: url, isDirectory: false, children: nil)
                DispatchQueue.main.async {
                    appState.moveFile(fileItem, to: targetDirectory)
                }
            }
        }
        return true
    }
}
