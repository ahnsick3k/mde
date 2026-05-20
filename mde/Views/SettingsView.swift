import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            AppearanceSettings()
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag(0)

            EditorSettings()
                .tabItem { Label("Editor", systemImage: "pencil") }
                .tag(1)

            PreviewSettings()
                .tabItem { Label("Preview", systemImage: "eye") }
                .tag(2)

            ThemePresetsView()
                .tabItem { Label("Presets", systemImage: "swatchpalette") }
                .tag(3)
        }
        .padding(20)
        .frame(width: 480, height: 400)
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
