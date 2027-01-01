import SwiftUI
import UIKit
import HuecastCore

/// The web app's fonts: Montserrat over the sky, Inter on the panels
enum Type {
    enum Weight { case light, regular, medium, semibold, bold }

    static func montserratName(_ w: Weight) -> String {
        switch w {
        case .light: return "Montserrat-Light"
        case .regular, .medium: return "Montserrat-Regular"
        case .semibold: return "Montserrat-SemiBold"
        case .bold: return "Montserrat-Bold"
        }
    }

    static func montserrat(_ size: CGFloat, _ w: Weight = .regular) -> Font {
        .custom(montserratName(w), fixedSize: size)
    }

    static func inter(_ size: CGFloat, _ w: Weight = .regular) -> Font {
        let name: String
        switch w {
        case .light, .regular: name = "Inter-Regular"
        case .medium: name = "Inter-Medium"
        case .semibold: name = "Inter-SemiBold"
        case .bold: name = "Inter-Bold"
        }
        return .custom(name, fixedSize: size)
    }

    /// CSS `ch`: the width of a 0
    static func ch(_ size: CGFloat, _ w: Weight) -> CGFloat {
        let font = UIFont(name: montserratName(w), size: size) ?? .systemFont(ofSize: size)
        return ("0" as NSString).size(withAttributes: [.font: font]).width
    }
}

/// Text colours over the sky: white, or dark ink on very pale skies
struct Ink: Equatable {
    var dark: Bool
    var main: Color { dark ? Color(Tokens.inkDark) : .white }
    var soft: Color { dark ? Color(Tokens.inkDark, opacity: 0.72) : .white.opacity(0.7) }
    var faint: Color { dark ? Color(Tokens.inkDark, opacity: 0.25) : .white.opacity(0.28) }
}
