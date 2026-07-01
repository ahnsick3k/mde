import SwiftUI

struct OutlineHeading: Identifiable, Hashable {
    let id: Int
    let level: Int
    let title: String
    let line: Int
    let location: Int
}

struct OutlineView: View {
    @EnvironmentObject var appState: AppState
    @State private var headings: [OutlineHeading] = []
    @State private var parseWorkItem: DispatchWorkItem?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Outline")
                    .font(.system(size: appState.theme.sidebarFontSize, weight: .semibold))
                Spacer()
                Text("\(headings.count)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)

            Divider()

            if headings.isEmpty {
                VStack(spacing: 6) {
                    Text("No headings")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("Add # headings to build an outline")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 18)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(headings) { heading in
                            Button {
                                NotificationCenter.default.post(name: .mdeScrollToHeading, object: heading)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(heading.title)
                                        .lineLimit(1)
                                        .font(.system(size: appState.theme.sidebarFontSize))
                                        .foregroundColor(.primary)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 6)
                                .padding(.leading, 12 + CGFloat(max(heading.level - 1, 0)) * 14)
                                .padding(.trailing, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .onAppear {
            scheduleHeadingParse(for: appState.currentContent)
        }
        .onChange(of: appState.currentContent) { content in
            scheduleHeadingParse(for: content)
        }
        .onDisappear {
            parseWorkItem?.cancel()
            parseWorkItem = nil
        }
    }

    private func scheduleHeadingParse(for content: String) {
        parseWorkItem?.cancel()

        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem {
            let parsed = Self.parseHeadings(from: content)
            DispatchQueue.main.async {
                guard !workItem.isCancelled else { return }
                headings = parsed
            }
        }

        parseWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.12, execute: workItem)
    }

    static func parseHeadings(from markdown: String) -> [OutlineHeading] {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
        var headings: [OutlineHeading] = []
        var location = 0
        var isInsideCodeBlock = false

        for (lineIndex, line) in lines.enumerated() {
            let lineString = String(line)
            let trimmed = lineString.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                isInsideCodeBlock.toggle()
            } else if !isInsideCodeBlock {
                let hashes = line.prefix { $0 == "#" }
                let hashCount = hashes.count
                if hashCount >= 1,
                   hashCount <= 6,
                   line.dropFirst(hashCount).first?.isWhitespace == true {
                    let rawTitle = String(line.dropFirst(hashCount)).trimmingCharacters(in: .whitespaces)
                    let title = strippedClosingHashes(from: rawTitle)

                    if !title.isEmpty {
                        headings.append(
                            OutlineHeading(
                                id: headings.count,
                                level: hashCount,
                                title: title,
                                line: lineIndex,
                                location: location
                            )
                        )
                    }
                }
            }

            location += lineString.utf16.count + 1
        }

        return headings
    }

    private static func strippedClosingHashes(from rawTitle: String) -> String {
        var title = rawTitle.trimmingCharacters(in: .whitespaces)
        guard title.hasSuffix("#") else { return title }

        while title.hasSuffix("#") {
            title.removeLast()
        }
        return title.trimmingCharacters(in: .whitespaces)
    }
}
