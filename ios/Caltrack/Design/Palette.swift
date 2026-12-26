import SwiftUI
import UIKit

extension Color {
    /// `strong` replaces the light colour when Increase Contrast is on.
    fileprivate init(light: UInt32, dark: UInt32, strong: UInt32? = nil) {
        self.init(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark { return UIColor(hex: dark) }
            return UIColor(hex: traits.accessibilityContrast == .high ? strong ?? light : light)
        })
    }
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The Laksa bowl colours. Use these names on screens, never raw values.
extension ShapeStyle where Self == Color {
    static var ink: Color { Color(light: 0x23271C, dark: 0xF2F3E8) }
    static var mutedInk: Color { Color(light: 0x5D6352, dark: 0xAEB59F, strong: 0x41463A) }
    static var card: Color { Color(light: 0xFFFFFF, dark: 0x20261A) }
    static var hairline: Color { Color(light: 0xE4E7D8, dark: 0x333B2A, strong: 0x8B927C) }
    /// Behind drawings, which keep their dark outlines in dark mode and so need a light tile.
    static var pictureTile: Color { Color(light: 0xEFF5E2, dark: 0xE3EDCF) }

    /// Buttons, links and the selected tab.
    static var leaf: Color { Color(light: 0x2F6B34, dark: 0x9AD07F, strong: 0x1F4F24) }
    static var onLeaf: Color { Color(light: 0xFFFFFF, dark: 0x14210F) }
    static var softLeaf: Color { Color(light: 0xDCEBC8, dark: 0x2F4023) }
    static var onSoftLeaf: Color { Color(light: 0x4A5A2C, dark: 0xC3D8A0, strong: 0x2F3B18) }

    /// The unfilled part of the arc and rings.
    static var track: Color { Color(light: 0xE8ECDC, dark: 0x343C2B) }
    static var calories: Color { Color(light: 0xEE8A2E, dark: 0xF5A04C, strong: 0xB55A08) }

    static var skyTop: Color { Color(light: 0xDDEBC6, dark: 0x24301A) }
    static var skyMiddle: Color { Color(light: 0xEFF3E0, dark: 0x181D13) }
    static var ground: Color { Color(light: 0xF8F8F0, dark: 0x12150F) }
}

enum Macro: CaseIterable {
    case protein, carbs, fat

    var name: String {
        switch self {
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    var icon: Image {
        switch self {
        case .protein: Image(.macroProtein)
        case .carbs: Image(.macroCarbs)
        case .fat: Image(.macroFat)
        }
    }

    var color: Color {
        switch self {
        case .protein: Color(light: 0xD9512F, dark: 0xF08463, strong: 0xA8361A)
        case .carbs: Color(light: 0xD99A1C, dark: 0xEBB84A, strong: 0x8A5E06)
        case .fat: Color(light: 0x3E86BE, dark: 0x7DB7E3, strong: 0x235F8E)
        }
    }

    /// For small icons, which need more contrast than the thick rings.
    var iconColor: Color {
        self == .carbs ? Color(light: 0xA8720A, dark: 0xEBB84A, strong: 0x8A5E06) : color
    }

    var softColor: Color {
        switch self {
        case .protein: Color(light: 0xFBE6DE, dark: 0x40271E)
        case .carbs: Color(light: 0xFBF0D3, dark: 0x3A3019)
        case .fat: Color(light: 0xDFECF6, dark: 0x1F3140)
        }
    }
}

/// The soft green sky behind every screen. It stays put while the content scrolls.
struct ScreenBackground: View {
    var body: some View {
        LinearGradient(
            stops: [.init(color: .skyTop, location: 0), .init(color: .skyMiddle, location: 0.36), .init(color: .ground, location: 0.73)],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
