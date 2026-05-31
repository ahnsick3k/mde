import SwiftUI

struct Theme: Codable, Equatable {
    // MARK: - Appearance
    var appearance: AppearanceMode = .system

    // MARK: - Editor
    var editorFontName: String = "SF Mono"
    var editorFontSize: CGFloat = 14
    var editorLineSpacing: CGFloat = 4
    var editorBackground: CodableColor = CodableColor(.clear)
    var editorForeground: CodableColor = CodableColor(.primary)
    var showLineNumbers: Bool = true
    var wordWrap: Bool = true

    // MARK: - Preview
    var previewFontName: String = "SF Pro"
    var previewFontSize: CGFloat = 15
    var previewCodeFontName: String = "SF Mono"
    var previewCodeFontSize: CGFloat = 13
    var previewMaxWidth: CGFloat = 800

    // MARK: - Sidebar
    var sidebarFontSize: CGFloat = 13

    // MARK: - Accent
    var accentColorHex: String = "#007AFF"

    // MARK: - Preset Themes
    enum AppearanceMode: String, Codable, CaseIterable {
        case system = "System"
        case light = "Light"
        case dark = "Dark"
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    // MARK: - Persistence

    private static var settingsURL: URL {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mde-theme.json")
        }
        let dir = appSupport.appendingPathComponent("mde")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("theme.json")
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: Self.settingsURL)
        }
    }

    static func load() -> Theme {
        guard let data = try? Data(contentsOf: settingsURL),
              let theme = try? JSONDecoder().decode(Theme.self, from: data) else {
            return Theme()
        }
        return theme
    }

    static let presets: [String: Theme] = [
        "Default": Theme(),
        "Minimal": {
            var t = Theme()
            t.editorFontName = "iA Writer Mono S"
            t.editorFontSize = 15
            t.editorLineSpacing = 6
            t.previewFontName = "iA Writer Duo S"
            t.showLineNumbers = false
            return t
        }(),
        "Code": {
            var t = Theme()
            t.editorFontName = "JetBrains Mono"
            t.editorFontSize = 13
            t.editorLineSpacing = 3
            t.previewCodeFontName = "JetBrains Mono"
            return t
        }()
    ]
}

// MARK: - CodableColor

struct CodableColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var opacity: Double

    init(_ color: Color) {
        if color == .clear {
            self.red = -1; self.green = -1; self.blue = -1; self.opacity = 0
        } else if color == .primary {
            self.red = -2; self.green = -2; self.blue = -2; self.opacity = 1
        } else {
            self.red = 0; self.green = 0; self.blue = 0; self.opacity = 1
        }
    }

    init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.opacity = opacity
    }

    var color: Color {
        if red == -1 { return .clear }
        if red == -2 { return .primary }
        return Color(red: red, green: green, blue: blue, opacity: opacity)
    }
}
