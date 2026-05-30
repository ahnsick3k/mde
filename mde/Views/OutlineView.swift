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

    private var headings: [OutlineHeading] {
        Self.parseHeadings(from: appState.currentContent)
    }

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
    }

    static func parseHeadings(from markdown: String) -> [OutlineHeading] {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
        var headings: [OutlineHeading] = []
        var location = 0
        var isInsideCodeBlock = false

        for (lineIndex, line) in lines.enumerated() {
            let lineString = String(line)
            let trimmed = lineString.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                isInsideCodeBlock.toggle()
            } else if !isInsideCodeBlock,
                      let match = lineString.range(of: #"^(#{1,6})\s+(.+?)\s*$"#, options: .regularExpression) {
                let headingLine = String(lineString[match])
                let hashes = headingLine.prefix { $0 == "#" }
                let rawTitle = headingLine.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
                let title = rawTitle.replacingOccurrences(of: #"\s+#+\s*$"#, with: "", options: .regularExpression)

                if !title.isEmpty {
                    headings.append(
                        OutlineHeading(
                            id: headings.count,
                            level: hashes.count,
                            title: title,
                            line: lineIndex,
                            location: location
                        )
                    )
                }
            }

            location += lineString.utf16.count + 1
        }

        return headings
    }
}
