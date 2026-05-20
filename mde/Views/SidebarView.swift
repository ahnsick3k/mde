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

                // Sort menu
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
                        .font(.system(size: 11))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 20)
                .help("Sort Files")

                Button(action: { appState.createNewFile() }) {
                    Image(systemName: "plus")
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
            .padding(.vertical, 8)

            Divider()

            // Workspace folders accordion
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
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(appState.workspaceFolders) { folder in
                            WorkspaceFolderSection(folder: folder)
                        }
                    }
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

// MARK: - Workspace Folder Accordion Section

struct WorkspaceFolderSection: View {
    @EnvironmentObject var appState: AppState
    let folder: WorkspaceFolder

    var body: some View {
        Section {
            if folder.isExpanded {
                let items = appState.folderFileTrees[folder.url] ?? []
                if items.isEmpty {
                    Text("Empty folder")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                } else {
                    ForEach(items) { item in
                        FileTreeRow(item: item, folderURL: folder.url)
                            .padding(.leading, 8)
                    }
                }
            }
        } header: {
            Button(action: { appState.toggleFolderExpanded(folder) }) {
                HStack(spacing: 6) {
                    Image(systemName: folder.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 12)
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.accentColor)
                    Text(folder.name)
                        .font(.system(size: appState.theme.sidebarFontSize - 1, weight: .semibold))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor))
            }
            .buttonStyle(.plain)
            .contextMenu {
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
        }
    }
}

// MARK: - File Tree Row with Drag & Drop

struct FileTreeRow: View {
    @EnvironmentObject var appState: AppState
    let item: FileItem
    let folderURL: URL

    var body: some View {
        if item.isDirectory {
            DisclosureGroup {
                if let children = item.children {
                    ForEach(children) { child in
                        FileTreeRow(item: child, folderURL: folderURL)
                    }
                }
            } label: {
                Label(item.name, systemImage: item.icon)
                    .lineLimit(1)
                    .font(.system(size: appState.theme.sidebarFontSize))
            }
            .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers, targetDirectory: item.url)
            }
        } else {
            HStack {
                Label(item.name, systemImage: item.icon)
                    .lineLimit(1)
                    .font(.system(size: appState.theme.sidebarFontSize))
                Spacer()
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
            .padding(.horizontal, 4)
            .background(
                appState.selectedFile?.url == item.url
                    ? Color.accentColor.opacity(0.15)
                    : Color.clear
            )
            .cornerRadius(4)
            .onTapGesture {
                appState.selectFile(item)
            }
            .onDrag {
                NSItemProvider(object: item.url as NSURL)
            }
            .contextMenu {
                Button("Show in Finder") {
                    NSWorkspace.shared.selectFile(item.url.path, inFileViewerRootedAtPath: "")
                }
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
