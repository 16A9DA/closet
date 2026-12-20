import SwiftUI

extension Color {
    // UIColor with a trait-collection closure lets one Color switch between light and dark values.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}

enum Theme {
    static let bg = Color(light: 0xfaf8f3, dark: 0x191a17)
    static let ink = Color(light: 0x25251f, dark: 0xf5f1e8)
    static let muted = Color(light: 0x635f54, dark: 0xbbb8aa)
    static let camel = Color(light: 0x94704b, dark: 0xd6ad83)
    static let accent = Color(light: 0x505b3d, dark: 0xbbc79e)
    static let onAccent = Color(light: 0xffffff, dark: 0x20251a)
    static let wash = Color(light: 0xe6ead9, dark: 0x353d2c)
    static let surface = Color(light: 0xf2eee6, dark: 0x292b25)
    static let photo = Color(light: 0xffffff, dark: 0x45453d)
    static let raised = Color(light: 0xfffcf6, dark: 0x20211d)
    static let glass = Color(light: 0xf6f2e9, dark: 0x2b2e25)
    static let line = Color(light: 0xe2dcd0, dark: 0x3a3d33)
}

extension View {
    func eyebrow(_ color: Color = Theme.camel) -> some View {
        self.font(.system(size: 10, weight: .semibold)).tracking(1.6).foregroundStyle(color)
    }
}
