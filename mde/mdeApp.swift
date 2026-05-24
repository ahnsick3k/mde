import SwiftUI

@main
struct mdeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1200, height: 800)
        .commands {
            // Replace system Close (⌘W) with Close Tab
            CommandGroup(replacing: .saveItem) {
                Button("Save") {
                    NotificationCenter.default.post(name: .mdeSave, object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)
                
                Divider()
                
                Button("Close Tab") {
                    NotificationCenter.default.post(name: .mdeCloseTab, object: nil)
                }
                .keyboardShortcut("w", modifiers: .command)
                
                Button("Close Window") {
                    NSApp.keyWindow?.close()
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])
            }
            
            // Keep system default ⌘N for new window
            CommandGroup(after: .newItem) {
                Button("New File") {
                    NotificationCenter.default.post(name: .mdeNewFile, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Open Folder...") {
                    NotificationCenter.default.post(name: .mdeOpenFolder, object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }

            CommandMenu("Format") {
                Button("Bold") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.bold)
                }
                .keyboardShortcut("b", modifiers: .command)

                Button("Italic") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.italic)
                }
                .keyboardShortcut("i", modifiers: .command)

                Button("Strikethrough") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.strikethrough)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Divider()

                Button("Heading 1") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.heading1)
                }

                Button("Heading 2") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.heading2)
                }

                Button("Heading 3") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.heading3)
                }

                Divider()

                Button("Code (Inline)") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.codeInline)
                }
                .keyboardShortcut("e", modifiers: .command)

                Button("Code Block") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.codeBlock)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Divider()

                Button("Bullet List") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.bulletList)
                }
                .keyboardShortcut(".", modifiers: [.command, .shift])

                Button("Numbered List") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.numberedList)
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])

                Button("Task List") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.taskList)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Divider()

                Button("Link") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.link)
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Image") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.image)
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Blockquote") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.blockquote)
                }
                .keyboardShortcut("'", modifiers: [.command, .shift])

                Button("Horizontal Rule") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.horizontalRule)
                }

                Button("Table") {
                    NotificationCenter.default.post(name: .mdeFormat, object: MarkdownFormatting.table)
                }
            }

            // Settings menu is provided by the Settings scene below

            CommandMenu("View") {
                Button("Toggle Sidebar") {
                    NotificationCenter.default.post(name: .mdeToggleSidebar, object: nil)
                }
                .keyboardShortcut("\\", modifiers: .command)

                Divider()

                Button("Zoom In") {
                    NotificationCenter.default.post(name: .mdeZoom, object: "in")
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Zoom Out") {
                    NotificationCenter.default.post(name: .mdeZoom, object: "out")
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Actual Size") {
                    NotificationCenter.default.post(name: .mdeZoom, object: "reset")
                }
                .keyboardShortcut("0", modifiers: .command)
            }

            // Close tab/window handled by AppDelegate key monitor
            CommandMenu("Tab") {
                ForEach(0..<9, id: \.self) { index in
                    Button("Tab \(index + 1)") {
                        NotificationCenter.default.post(name: .mdeSwitchTab, object: index)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }

        Settings {
            SettingsView()
        }
    }
}

// MARK: - AppDelegate (intercept ⌘W for Close Tab)

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var keyMonitor: Any?
    var menuObserver: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Intercept ⌘W at app level to close tab instead of window
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "w" {
                if event.modifierFlags.contains(.shift) {
                    NSApp.keyWindow?.close()
                } else {
                    NotificationCenter.default.post(name: .mdeCloseTab, object: nil)
                }
                return nil
            }
            return event
        }

        // Periodically patch file menu until it sticks
        menuObserver = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            if self.patchFileMenu() {
                // Keep observing for SwiftUI rebuilds
            }
        }
    }

    @discardableResult
    private func patchFileMenu() -> Bool {
        guard let mainMenu = NSApp.mainMenu else { return false }
        var patched = false

        for item in mainMenu.items {
            guard let submenu = item.submenu else { continue }

            // Find and remove system "Close" (⌘W)
            let closeItems = submenu.items.filter {
                $0.title == "Close" && $0.keyEquivalent == "w" &&
                $0.keyEquivalentModifierMask == .command
            }
            for mi in closeItems {
                submenu.removeItem(mi)
                patched = true
            }

            // Set delegate to intercept rebuilds
            if submenu.items.contains(where: { $0.title == "Save" }) {
                submenu.delegate = self

                // Add Close Tab / Close Window if missing
                if !submenu.items.contains(where: { $0.title == "Close Tab" }) {
                    submenu.addItem(NSMenuItem.separator())

                    let closeTabItem = NSMenuItem(title: "Close Tab", action: #selector(closeTabAction), keyEquivalent: "w")
                    closeTabItem.keyEquivalentModifierMask = .command
                    closeTabItem.target = self
                    submenu.addItem(closeTabItem)

                    let closeWindowItem = NSMenuItem(title: "Close Window", action: #selector(closeWindowAction), keyEquivalent: "W")
                    closeWindowItem.keyEquivalentModifierMask = [.command, .shift]
                    closeWindowItem.target = self
                    submenu.addItem(closeWindowItem)
                    patched = true
                }
            }
        }
        return patched
    }

    // NSMenuDelegate - patch before menu opens
    func menuNeedsUpdate(_ menu: NSMenu) {
        let closeItems = menu.items.filter {
            $0.title == "Close" && $0.keyEquivalent == "w" &&
            $0.keyEquivalentModifierMask == .command
        }
        for mi in closeItems { menu.removeItem(mi) }
    }

    @objc private func closeTabAction() {
        NotificationCenter.default.post(name: .mdeCloseTab, object: nil)
    }

    @objc private func closeWindowAction() {
        NSApp.keyWindow?.close()
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let mdeNewFile = Notification.Name("mdeNewFile")
    static let mdeOpenFolder = Notification.Name("mdeOpenFolder")
    static let mdeSave = Notification.Name("mdeSave")
    static let mdeFormat = Notification.Name("mdeFormat")
    static let mdeShowSettings = Notification.Name("mdeShowSettings")
    static let mdeToggleSidebar = Notification.Name("mdeToggleSidebar")
    static let mdeZoom = Notification.Name("mdeZoom")
    static let mdeCloseTab = Notification.Name("mdeCloseTab")
    static let mdeSwitchTab = Notification.Name("mdeSwitchTab")
    static let mdeFlushContent = Notification.Name("mdeFlushContent")
}
