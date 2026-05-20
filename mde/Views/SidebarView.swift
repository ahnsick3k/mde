import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(appState.rootDirectory?.lastPathComponent ?? "No Folder")
                    .font(.system(size: appState.theme.sidebarFontSize, weight: .semibold))
                    .lineLimit(1)
                Spacer()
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
                .help("Open Folder")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            // File Tree
            if appState.fileTree.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    Text("No files")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Button("Open Folder") {
                        appState.openFolder()
                    }
                    .buttonStyle(.link)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(selection: Binding(
                    get: { appState.selectedFile },
                    set: { file in
                        if let file = file { appState.selectFile(file) }
                    }
                )) {
                    ForEach(appState.fileTree) { item in
                        FileTreeRow(item: item)
                    }
                }
                .listStyle(.sidebar)
                .font(.system(size: appState.theme.sidebarFontSize))
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

struct FileTreeRow: View {
    @EnvironmentObject var appState: AppState
    let item: FileItem

    var body: some View {
        if item.isDirectory {
            DisclosureGroup {
                if let children = item.children {
                    ForEach(children) { child in
                        FileTreeRow(item: child)
                    }
                }
            } label: {
                Label(item.name, systemImage: item.icon)
                    .lineLimit(1)
            }
        } else {
            Label(item.name, systemImage: item.icon)
                .lineLimit(1)
                .tag(item)
                .contextMenu {
                    Button("Show in Finder") {
                        NSWorkspace.shared.selectFile(item.url.path, inFileViewerRootedAtPath: "")
                    }
                    Button("Delete", role: .destructive) {
                        appState.deleteFile(item)
                    }
                }
        }
    }
}
