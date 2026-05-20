import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationSplitView(columnVisibility: $appState.sidebarVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
        } detail: {
            LiveEditorView()
        }
        .navigationSplitViewStyle(.balanced)
        .preferredColorScheme(appState.preferredColorScheme)
        .onAppear {
            appState.loadRootDirectory()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
