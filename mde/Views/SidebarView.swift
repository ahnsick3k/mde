import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage("outlinePanelHeight") private var outlinePanelHeight: Double = 200
    @AppStorage("isOutlinePanelCollapsed") private var isOutlinePanelCollapsed = false
    @State private var outlineDragStartHeight: Double?
    @State private var outlineHeadingCount = 0
    @State private var outlineCountWorkItem: DispatchWorkItem?

    private var hasOutlineContent: Bool {
        appState.selectedFile != nil && !appState.currentContent.isEmpty
    }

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
                                    HeroIcon(.check, size: 14)
                                }
                            }
                        }
                    }
                } label: {
                    HeroIcon(.arrowsUpDown, size: 14)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 20)
                .help("Sort Files")

                Button(action: { appState.createNewFile() }) {
                    HeroIcon(.documentPlus, size: 14)
                }
                .buttonStyle(.plain)
                .help("New File")

                Button(action: { appState.openFolder() }) {
                    HeroIcon(.folderPlus, size: 14)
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
                    HeroIcon(.documentMagnifyingGlass, size: 32)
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

            if hasOutlineContent {
                ResizableOutlinePanel(
                    height: $outlinePanelHeight,
                    dragStartHeight: $outlineDragStartHeight,
                    isCollapsed: $isOutlinePanelCollapsed,
                    headingCount: outlineHeadingCount
                )
                .environmentObject(appState)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .onAppear {
            scheduleOutlineCount(for: appState.currentContent)
        }
        .onChange(of: appState.currentContent) { content in
            scheduleOutlineCount(for: content)
        }
        .onDisappear {
            outlineCountWorkItem?.cancel()
            outlineCountWorkItem = nil
        }
    }

    private func scheduleOutlineCount(for content: String) {
        outlineCountWorkItem?.cancel()

        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem {
            let count = OutlineView.parseHeadings(from: content).count
            DispatchQueue.main.async {
                guard !workItem.isCancelled else { return }
                outlineHeadingCount = count
            }
        }

        outlineCountWorkItem = workItem
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }
}

// MARK: - Resizable Outline Panel

private struct ResizableOutlinePanel: View {
    @EnvironmentObject var appState: AppState
    @Binding var height: Double
    @Binding var dragStartHeight: Double?
    @Binding var isCollapsed: Bool
    let headingCount: Int

    private let minHeight: Double = 96
    private let maxHeight: Double = 520
    private let collapsedHeight: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            Divider()

            OutlineResizeHandle(
                height: $height,
                dragStartHeight: $dragStartHeight,
                minHeight: minHeight,
                maxHeight: maxHeight
            )
            .disabled(isCollapsed)

            if isCollapsed {
                collapsedHeader
                    .frame(height: collapsedHeight)
            } else {
                OutlineView()
                    .frame(height: CGFloat(clampedHeight))
            }
        }
        .contextMenu {
            outlineMenuItems
        }
    }

    private var collapsedHeader: some View {
        Button {
            isCollapsed = false
        } label: {
            HStack(spacing: 8) {
                HeroIcon(.chevronUp, size: 13)
                    .foregroundColor(.secondary)
                    .frame(width: 14)
                Text("Outline")
                    .font(.system(size: appState.theme.sidebarFontSize, weight: .semibold))
                Spacer()
                Text("\(headingCount)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show Outline")
    }

    @ViewBuilder
    private var outlineMenuItems: some View {
        if isCollapsed {
            Button("Show Outline") {
                isCollapsed = false
            }
        } else {
            Button("Hide Outline") {
                isCollapsed = true
            }
            Button("Reset Outline Height") {
                height = 200
            }
        }
    }

    private var clampedHeight: Double {
        min(max(height, minHeight), maxHeight)
    }
}

private struct OutlineResizeHandle: View {
    @Binding var height: Double
    @Binding var dragStartHeight: Double?
    let minHeight: Double
    let maxHeight: Double
    @State private var isHovered = false

    var body: some View {
        Rectangle()
            .fill(isHovered ? Color.accentColor.opacity(0.35) : Color.clear)
            .frame(height: 6)
            .overlay(
                Capsule()
                    .fill(Color.secondary.opacity(isHovered ? 0.65 : 0.28))
                    .frame(width: 36, height: 2)
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let start = dragStartHeight ?? height
                        dragStartHeight = start
                        height = min(max(start - Double(value.translation.height), minHeight), maxHeight)
                    }
                    .onEnded { _ in
                        dragStartHeight = nil
                    }
            )
            .help("Resize Outline")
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
                HeroIcon(folder.isExpanded ? .chevronDown : .chevronRight, size: 13)
                    .foregroundColor(.secondary)
                    .frame(width: 14)
                HeroIcon(.folder, size: 16)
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
                HeroIcon(item.isExpanded ? .chevronDown : .chevronRight, size: 12)
                    .foregroundColor(.secondary)
                    .frame(width: 10)
            }

            HeroIcon(item.icon, size: item.isDirectory ? 14 : 13)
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
