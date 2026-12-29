import SwiftUI
import UIKit

/// Every color and size, in one place.
enum Theme {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
    static let strip = Color(uiColor: pair(0x3B2A45, 0x17131A))
    static let bar = Color(uiColor: pair(0x553C63, 0x2A2130))
    static let barIcon = Color(uiColor: pair(0xFFFFFF, 0xF2EDE4))
    static let tile = Color(uiColor: UIColor(hex: 0xF6D9CE))
    static let tileIcon = Color(uiColor: UIColor(hex: 0x553C63))
    static let background = Color(uiColor: pair(0xF1ECE4, 0x1B1A18))
    static let panel = Color(uiColor: pair(0xFBF8F2, 0x24221F))
    static let text = Color(uiColor: pair(0x26231F, 0xF2EDE4))
    static let small = Color(uiColor: pair(0x5F5A52, 0xB5AEA3))
    static let accent = Color(uiColor: pair(0xB4472A, 0xF0906F))
    /// Words on a button filled with the accent.
    static let onAccent = Color(uiColor: pair(0xFFFFFF, 0x26231F))
    static let danger = Color(uiColor: pair(0xB3261E, 0xF2A59F))

    static let accentUI = pair(0xB4472A, 0xF0906F)
    static let panelUI = pair(0xFBF8F2, 0x24221F)
    static func answer(dark: Bool) -> UIColor { UIColor(hex: dark ? 0x8FBCEB : 0x1F5FA8) }

    static let button: CGFloat = 44, corner: CGFloat = 8, menuCorner: CGFloat = 14, sidebar: CGFloat = 272
    static let covers: [UInt32] = [0x2F5B66, 0xA65A3A, 0x6B4630, 0x7A2E3A, 0x553C63, 0x8C8570, 0x34466B]
    static let folders: [UInt32] = [0x7C9BD6, 0xC77BA6, 0x6FB59B, 0xE0A24A]
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// A 44-point icon button with a name for VoiceOver.
struct IconButton: View {
    let name: String, symbol: String
    var selected = false
    var tint = Theme.barIcon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(selected ? Theme.tileIcon : tint)
                .frame(width: 36, height: 36)
                .background(selected ? Theme.tile : .clear, in: RoundedRectangle(cornerRadius: Theme.corner))
                .frame(width: Theme.button, height: Theme.button)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(name)
    }
}

/// The icon of a menu, as large as an `IconButton`.
struct MenuIcon: View {
    let symbol: String
    var tint = Theme.text
    init(_ s: String, tint: Color = Theme.text) { symbol = s; self.tint = tint }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(tint).frame(width: Theme.button, height: Theme.button).contentShape(Rectangle())
    }
}

/// The label of a small button with words.
struct Pill: View {
    let name: String
    var tint = Theme.text, fill = Theme.small.opacity(0.14)
    var body: some View {
        Text(name).font(.footnote.weight(.semibold)).foregroundStyle(tint).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 32)
            .background(fill, in: Capsule()).frame(minHeight: Theme.button).contentShape(Rectangle())
    }
}

extension View {
    /// The one button that matters most on a screen.
    func mainButton() -> some View { buttonStyle(.borderedProminent).foregroundStyle(Theme.onAccent) }
    func card() -> some View {
        background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.menuCorner))
            .shadow(color: .black.opacity(0.14), radius: 10, y: 3)
    }
}
