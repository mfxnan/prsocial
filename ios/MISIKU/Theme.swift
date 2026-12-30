import SwiftUI

enum AppTheme {
    static let crimsonTop = Color(hex: "DF3434")
    static let crimsonBottom = Color(hex: "B81D24")
    static let pillRed = Color(hex: "D2312E")
    static let coralIcon = Color(hex: "DE5252")

    static let heroPink = Color(hex: "E91E63")
    static let heroMagenta = Color(hex: "C51162")
    static let heroPurple = Color(hex: "9C1AB1")

    static let yellowAccent = Color(hex: "FFE042")
    static let pageBg = Color(hex: "F8F9FB")
    static let cardBg = Color.white
    static let border = Color(hex: "E6EAF0")
    static let ink = Color(hex: "1E242C")
    static let dim = Color(hex: "7B8494")

    static let okGreen = Color(hex: "2FBF71")
    static let warnAmber = Color(hex: "F59E0B")
    static let badRed = Color(hex: "E5484D")
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

struct HeaderWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height * 0.45))
        p.addCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.30),
            control1: CGPoint(x: rect.width * 0.35, y: rect.height * 0.10),
            control2: CGPoint(x: rect.width * 0.70, y: rect.height * 0.65)
        )
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}
