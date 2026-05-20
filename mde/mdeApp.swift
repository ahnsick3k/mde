import SwiftUI

@main
struct mdeApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New File") {
                    appState.createNewFile()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Open Folder...") {
                    appState.openFolder()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }

            CommandGroup(after: .newItem) {
                Button("Save") {
                    appState.saveCurrentFile()
                }
                .keyboardShortcut("s", modifiers: .command)
            }

            CommandMenu("Format") {
                Button("Bold") {
                    appState.applyFormatting(.bold)
                }
                .keyboardShortcut("b", modifiers: .command)

                Button("Italic") {
                    appState.applyFormatting(.italic)
                }
                .keyboardShortcut("i", modifiers: .command)

                Button("Strikethrough") {
                    appState.applyFormatting(.strikethrough)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Divider()

                Button("Heading 1") {
                    appState.applyFormatting(.heading1)
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Heading 2") {
                    appState.applyFormatting(.heading2)
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Heading 3") {
                    appState.applyFormatting(.heading3)
                }
                .keyboardShortcut("3", modifiers: .command)

                Divider()

                Button("Code (Inline)") {
                    appState.applyFormatting(.codeInline)
                }
                .keyboardShortcut("e", modifiers: .command)

                Button("Code Block") {
                    appState.applyFormatting(.codeBlock)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Divider()

                Button("Bullet List") {
                    appState.applyFormatting(.bulletList)
                }
                .keyboardShortcut(".", modifiers: [.command, .shift])

                Button("Numbered List") {
                    appState.applyFormatting(.numberedList)
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])

                Button("Task List") {
                    appState.applyFormatting(.taskList)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Divider()

                Button("Link") {
                    appState.applyFormatting(.link)
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Image") {
                    appState.applyFormatting(.image)
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Blockquote") {
                    appState.applyFormatting(.blockquote)
                }
                .keyboardShortcut("'", modifiers: [.command, .shift])

                Button("Horizontal Rule") {
                    appState.applyFormatting(.horizontalRule)
                }

                Button("Table") {
                    appState.applyFormatting(.table)
                }
            }

            CommandGroup(replacing: .appSettings) {
                Button("Settings...") {
                    appState.showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("View") {
                Button("Toggle Sidebar") {
                    appState.showSidebar.toggle()
                }
                .keyboardShortcut("\\", modifiers: .command)

                Divider()

                Button("Zoom In") {
                    appState.zoomIn()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Zoom Out") {
                    appState.zoomOut()
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Actual Size") {
                    appState.zoomReset()
                }
                .keyboardShortcut("0", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}
