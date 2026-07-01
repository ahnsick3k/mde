import SwiftUI

struct SettingsView: View {
    @ObservedObject private var appState = AppState.shared
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            AppearanceSettings()
                .tabItem {
                    HeroIcon(.paintBrush)
                    Text("Appearance")
                }
                .tag(0)

            EditorSettings()
                .tabItem {
                    HeroIcon(.pencil)
                    Text("Editor")
                }
                .tag(1)

            PreviewSettings()
                .tabItem {
                    HeroIcon(.eye)
                    Text("Preview")
                }
                .tag(2)

            ShortcutsSettings()
                .tabItem {
                    HeroIcon(.commandLine)
                    Text("Shortcuts")
                }
                .tag(3)

            ThemePresetsView()
                .tabItem {
                    HeroIcon(.swatch)
                    Text("Presets")
                }
                .tag(4)
        }
        .environmentObject(appState)
        .padding(20)
        .frame(width: 520, height: 460)
    }
}

// MARK: - Appearance Settings

struct AppearanceSettings: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Form {
            Section("Theme Mode") {
                Picker("Appearance", selection: $appState.theme.appearance) {
                    ForEach(Theme.AppearanceMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: appState.theme.appearance, perform: { _ in
                    appState.preferredColorScheme = appState.theme.colorScheme
                })
            }

            Section("Accent Color") {
                HStack {
                    TextField("Hex Color", text: $appState.theme.accentColorHex)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)

                    // Color previews
                    ForEach(["#007AFF", "#FF6B35", "#10B981", "#8B5CF6", "#EC4899", "#F59E0B"], id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle().stroke(appState.theme.accentColorHex == hex ? Color.primary : Color.clear, lineWidth: 2)
                            )
                            .onTapGesture {
                                appState.theme.accentColorHex = hex
                            }
                    }
                }
            }

            Section("Sidebar") {
                HStack {
                    Text("Font Size")
                    Slider(value: $appState.theme.sidebarFontSize, in: 11...16, step: 1)
                    Text("\(Int(appState.theme.sidebarFontSize))px")
                        .frame(width: 35)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Editor Settings

struct EditorSettings: View {
    @EnvironmentObject var appState: AppState

    private let fontOptions = [
        "SF Mono", "Menlo", "Monaco", "JetBrains Mono",
        "Fira Code", "Source Code Pro", "iA Writer Mono S"
    ]

    var body: some View {
        Form {
            Section("Font") {
                Picker("Font Family", selection: $appState.theme.editorFontName) {
                    ForEach(fontOptions, id: \.self) { font in
                        Text(font).font(.custom(font, size: 13)).tag(font)
                    }
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $appState.theme.editorFontSize, in: 10...24, step: 1)
                    Text("\(Int(appState.theme.editorFontSize))px")
                        .frame(width: 35)
                }
            }

            Section("Layout") {
                HStack {
                    Text("Line Spacing")
                    Slider(value: $appState.theme.editorLineSpacing, in: 0...12, step: 1)
                    Text("\(Int(appState.theme.editorLineSpacing))px")
                        .frame(width: 35)
                }

                Toggle("Word Wrap", isOn: $appState.theme.wordWrap)
                Toggle("Show Line Numbers", isOn: $appState.theme.showLineNumbers)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Preview Settings

struct PreviewSettings: View {
    @EnvironmentObject var appState: AppState

    private let fontOptions = [
        "SF Pro", "Helvetica Neue", "Georgia", "Charter",
        "iA Writer Duo S", "Avenir Next"
    ]

    private let codeFontOptions = [
        "SF Mono", "Menlo", "JetBrains Mono", "Fira Code", "Source Code Pro"
    ]

    var body: some View {
        Form {
            Section("Text Font") {
                Picker("Font Family", selection: $appState.theme.previewFontName) {
                    ForEach(fontOptions, id: \.self) { font in
                        Text(font).tag(font)
                    }
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $appState.theme.previewFontSize, in: 12...22, step: 1)
                    Text("\(Int(appState.theme.previewFontSize))px")
                        .frame(width: 35)
                }
            }

            Section("Code Font") {
                Picker("Font Family", selection: $appState.theme.previewCodeFontName) {
                    ForEach(codeFontOptions, id: \.self) { font in
                        Text(font).tag(font)
                    }
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $appState.theme.previewCodeFontSize, in: 10...20, step: 1)
                    Text("\(Int(appState.theme.previewCodeFontSize))px")
                        .frame(width: 35)
                }
            }

            Section("Layout") {
                HStack {
                    Text("Max Width")
                    Slider(value: $appState.theme.previewMaxWidth, in: 500...1200, step: 50)
                    Text("\(Int(appState.theme.previewMaxWidth))px")
                        .frame(width: 50)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Theme Presets

struct ThemePresetsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Form {
            Section("Presets") {
                ForEach(Array(Theme.presets.keys.sorted()), id: \.self) { name in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(name)
                                .font(.headline)
                            if let preset = Theme.presets[name] {
                                Text("\(preset.editorFontName), \(Int(preset.editorFontSize))px")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Button("Apply") {
                            if var preset = Theme.presets[name] {
                                preset.appearance = appState.theme.appearance
                                appState.theme = preset
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Custom") {
                HStack {
                    Text("Reset to default settings")
                    Spacer()
                    Button("Reset All") {
                        appState.theme = Theme()
                        appState.preferredColorScheme = nil
                    }
                    .foregroundColor(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Shortcuts Settings

struct ShortcutsSettings: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var shortcutStore = ShortcutStore.shared

    var body: some View {
        Form {
            Section("File") {
                EditableShortcutRow(action: .newFile, store: shortcutStore)
                EditableShortcutRow(action: .openFolder, store: shortcutStore)
                EditableShortcutRow(action: .save, store: shortcutStore)
                EditableShortcutRow(action: .closeTab, store: shortcutStore)
                EditableShortcutRow(action: .closeWindow, store: shortcutStore)
            }

            Section("Format") {
                EditableShortcutRow(action: .bold, store: shortcutStore)
                EditableShortcutRow(action: .italic, store: shortcutStore)
                EditableShortcutRow(action: .strikethrough, store: shortcutStore)
                EditableShortcutRow(action: .codeInline, store: shortcutStore)
                EditableShortcutRow(action: .codeBlock, store: shortcutStore)
                EditableShortcutRow(action: .link, store: shortcutStore)
            }

            Section("View") {
                EditableShortcutRow(action: .toggleSidebar, store: shortcutStore)
                EditableShortcutRow(action: .zoomIn, store: shortcutStore)
                EditableShortcutRow(action: .zoomOut, store: shortcutStore)
                EditableShortcutRow(action: .actualSize, store: shortcutStore)
            }

            Section("General") {
                Toggle("Auto-save on tab switch", isOn: $appState.autoSaveOnSwitch)
                Toggle("Confirm before closing edited tab", isOn: $appState.confirmCloseEditedTab)
                Toggle("Restore tabs on launch", isOn: $appState.restoreTabsOnLaunch)

                Picker("Default editor mode", selection: $appState.defaultEditorMode) {
                    Text("Edit (WYSIWYG)").tag(0)
                    Text("Code").tag(1)
                    Text("Split").tag(2)
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset All Shortcuts") {
                        shortcutStore.resetAll()
                    }
                    .foregroundColor(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Shortcut Action Definitions

enum ShortcutAction: String, CaseIterable {
    case newFile, openFolder, save, closeTab, closeWindow
    case bold, italic, strikethrough, codeInline, codeBlock, link
    case toggleSidebar, zoomIn, zoomOut, actualSize

    var label: String {
        switch self {
        case .newFile: return "New File"
        case .openFolder: return "Open Folder"
        case .save: return "Save"
        case .closeTab: return "Close Tab"
        case .closeWindow: return "Close Window"
        case .bold: return "Bold"
        case .italic: return "Italic"
        case .strikethrough: return "Strikethrough"
        case .codeInline: return "Code Inline"
        case .codeBlock: return "Code Block"
        case .link: return "Link"
        case .toggleSidebar: return "Toggle Sidebar"
        case .zoomIn: return "Zoom In"
        case .zoomOut: return "Zoom Out"
        case .actualSize: return "Actual Size"
        }
    }

    var defaultBinding: ShortcutBinding {
        switch self {
        case .newFile: return ShortcutBinding(key: "n", modifiers: [.command, .shift])
        case .openFolder: return ShortcutBinding(key: "o", modifiers: [.command, .shift])
        case .save: return ShortcutBinding(key: "s", modifiers: [.command])
        case .closeTab: return ShortcutBinding(key: "w", modifiers: [.command])
        case .closeWindow: return ShortcutBinding(key: "w", modifiers: [.command, .shift])
        case .bold: return ShortcutBinding(key: "b", modifiers: [.command])
        case .italic: return ShortcutBinding(key: "i", modifiers: [.command])
        case .strikethrough: return ShortcutBinding(key: "d", modifiers: [.command, .shift])
        case .codeInline: return ShortcutBinding(key: "e", modifiers: [.command])
        case .codeBlock: return ShortcutBinding(key: "e", modifiers: [.command, .shift])
        case .link: return ShortcutBinding(key: "k", modifiers: [.command])
        case .toggleSidebar: return ShortcutBinding(key: "\\", modifiers: [.command])
        case .zoomIn: return ShortcutBinding(key: "+", modifiers: [.command])
        case .zoomOut: return ShortcutBinding(key: "-", modifiers: [.command])
        case .actualSize: return ShortcutBinding(key: "0", modifiers: [.command])
        }
    }
}

// MARK: - Shortcut Binding Model

struct ShortcutBinding: Codable, Equatable {
    var key: String
    var modifiers: [ModifierKey]

    enum ModifierKey: String, Codable {
        case command, shift, option, control
    }

    var displayString: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        parts.append(key.uppercased())
        return parts.joined()
    }
}

// MARK: - Shortcut Store

class ShortcutStore: ObservableObject {
    static let shared = ShortcutStore()

    @Published var bindings: [String: ShortcutBinding] = [:]

    private let storageKey = "mde_shortcut_bindings"

    init() {
        load()
    }

    func binding(for action: ShortcutAction) -> ShortcutBinding {
        bindings[action.rawValue] ?? action.defaultBinding
    }

    func setBinding(_ binding: ShortcutBinding, for action: ShortcutAction) {
        bindings[action.rawValue] = binding
        save()
    }

    func resetAll() {
        bindings = [:]
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: ShortcutBinding].self, from: data) else { return }
        bindings = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bindings) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        objectWillChange.send()
    }
}

// MARK: - Editable Shortcut Row

struct EditableShortcutRow: View {
    let action: ShortcutAction
    @ObservedObject var store: ShortcutStore
    @State private var isRecording = false

    var body: some View {
        HStack {
            Text(action.label)
            Spacer()
            if isRecording {
                Text("Press shortcut…")
                    .font(.system(size: 12))
                    .foregroundColor(.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.accentColor, lineWidth: 1)
                    )
                    .background(KeyRecorderView { binding in
                        if let binding = binding {
                            store.setBinding(binding, for: action)
                        }
                        isRecording = false
                    })
            } else {
                Text(store.binding(for: action).displayString)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .onTapGesture { isRecording = true }
            }
        }
    }
}

// MARK: - Key Recorder (NSEvent based)

struct KeyRecorderView: NSViewRepresentable {
    let onRecord: (ShortcutBinding?) -> Void

    func makeNSView(context: Context) -> KeyRecorderNSView {
        let view = KeyRecorderNSView()
        view.onRecord = onRecord
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ nsView: KeyRecorderNSView, context: Context) {}
}

class KeyRecorderNSView: NSView {
    var onRecord: ((ShortcutBinding?) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else {
            onRecord?(nil)
            return
        }

        var modifiers: [ShortcutBinding.ModifierKey] = []
        if event.modifierFlags.contains(.command) { modifiers.append(.command) }
        if event.modifierFlags.contains(.shift) { modifiers.append(.shift) }
        if event.modifierFlags.contains(.option) { modifiers.append(.option) }
        if event.modifierFlags.contains(.control) { modifiers.append(.control) }

        // Require at least ⌘
        guard modifiers.contains(.command) else {
            if event.keyCode == 53 { // Escape
                onRecord?(nil)
            }
            return
        }

        let key = chars.count == 1 ? chars : String(chars.first!)
        let binding = ShortcutBinding(key: key, modifiers: modifiers)
        onRecord?(binding)
    }

    override func flagsChanged(with event: NSEvent) {}
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: Double
        r = Double((int >> 16) & 0xFF) / 255.0
        g = Double((int >> 8) & 0xFF) / 255.0
        b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
