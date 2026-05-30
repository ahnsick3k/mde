import SwiftUI

struct StatusBarView: View {
    @EnvironmentObject var appState: AppState

    private var wordCount: Int {
        appState.currentContent
            .split { $0.isWhitespace || $0.isNewline }
            .count
    }

    private var characterCount: Int {
        appState.currentContent.count
    }

    private var readingTimeText: String {
        guard wordCount > 0 else { return "0 min read" }
        let minutes = max(1, Int(ceil(Double(wordCount) / 200.0)))
        return "\(minutes) min read"
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(wordCount) words")
            Text("\(characterCount) characters")
            Text(readingTimeText)
            Spacer()
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .padding(.horizontal, 10)
        .frame(height: 20)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}
