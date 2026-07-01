import SwiftUI

enum HeroIconName: String {
    case arrowPath = "hero-arrow-path"
    case arrowsPointingIn = "hero-arrows-pointing-in"
    case arrowsPointingOut = "hero-arrows-pointing-out"
    case arrowsUpDown = "hero-arrows-up-down"
    case check = "hero-check"
    case chevronDown = "hero-chevron-down"
    case chevronRight = "hero-chevron-right"
    case chevronUp = "hero-chevron-up"
    case codeBracket = "hero-code-bracket"
    case commandLine = "hero-command-line"
    case document = "hero-document"
    case documentMagnifyingGlass = "hero-document-magnifying-glass"
    case documentPlus = "hero-document-plus"
    case documentText = "hero-document-text"
    case eye = "hero-eye"
    case folder = "hero-folder"
    case folderPlus = "hero-folder-plus"
    case magnifyingGlass = "hero-magnifying-glass"
    case minus = "hero-minus"
    case paintBrush = "hero-paint-brush"
    case pencil = "hero-pencil"
    case pencilSquare = "hero-pencil-square"
    case photo = "hero-photo"
    case plus = "hero-plus"
    case swatch = "hero-swatch"
    case viewColumns = "hero-view-columns"
    case xCircle = "hero-x-circle"
    case xMark = "hero-x-mark"
}

struct HeroIcon: View {
    let name: HeroIconName
    var size: CGFloat

    init(_ name: HeroIconName, size: CGFloat = 16) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name.rawValue)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}
