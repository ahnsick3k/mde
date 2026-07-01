import SwiftUI

struct StatusBarView: View {
    @EnvironmentObject var appState: AppState
    @State private var wordCount = 0
    @State private var characterCount = 0
    @State private var statsWorkItem: DispatchWorkItem?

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
        .onAppear {
            scheduleStatsUpdate(for: appState.currentContent)
        }
        .onChange(of: appState.currentContent) { content in
            scheduleStatsUpdate(for: content)
        }
        .onDisappear {
            statsWorkItem?.cancel()
            statsWorkItem = nil
        }
    }

    private func scheduleStatsUpdate(for content: String) {
        statsWorkItem?.cancel()

        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem {
            let words = content.split { $0.isWhitespace || $0.isNewline }.count
            let characters = content.count
            DispatchQueue.main.async {
                guard !workItem.isCancelled else { return }
                wordCount = words
                characterCount = characters
            }
        }

        statsWorkItem = workItem
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.18, execute: workItem)
    }
}
