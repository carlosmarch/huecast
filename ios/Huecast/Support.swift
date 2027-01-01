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

/// css/tokens.css: glass and overlays
enum Glass {
    static let fill = Color.white.opacity(0.12)
    static let hover = Color.white.opacity(0.17)
    static let row = Color.white.opacity(0.08)
    static let stroke = Color.white.opacity(0.16)
    static let strokeStrong = Color.white.opacity(0.45)
    static let soft = Color.white.opacity(0.55)
    static let placeholder = Color.white.opacity(0.45)
    static let scrim = Color(red: 20 / 255, green: 20 / 255, blue: 20 / 255, opacity: 0.42)
    static let backdrop = Color.black.opacity(0.3)
    static let toast = Color.black.opacity(0.45)
}

/// cubic-bezier(0.22, 1, 0.36, 1), the web app's --ease
func ease(_ duration: Double) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }

/// The measurements in css/style.css for this screen
struct Metrics: Equatable {
    var size: CGSize
    var safe: EdgeInsets

    /// @media (max-height: 500px) and (min-width: 900px)
    var short: Bool { size.height <= 500 }
    var wide: Bool { size.width >= 900 }

    private func clamp(_ lo: CGFloat, _ v: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(v, lo), hi) }

    var gutter: CGFloat { max(16, safe.leading, safe.trailing) }
    var topEdge: CGFloat { max(14, safe.top) }
    var icon: CGFloat { short ? 72 : clamp(84, size.width * 0.24, 104) }

    var contentTop: CGFloat { short ? 48 : 72 }
    var contentBottom: CGFloat { short ? 110 : 150 }
    var conditionSize: CGFloat { clamp(14, size.width * 0.036, 16) }
    var conditionGap: CGFloat { short ? 18 : clamp(28, size.height * 0.06, 44) }
    var tempSize: CGFloat { short ? 36 : clamp(40, size.width * 0.11, 56) }
    var tempGap: CGFloat { short ? 14 : clamp(24, size.height * 0.05, 36) }

    // timeline. The wide rules come last in the CSS, so they win
    var trackHeight: CGFloat { wide ? 84 : short ? 54 : 70 }
    var trackActive: CGFloat { wide ? 130 : short ? 76 : 116 }
    var trackClean: CGFloat { wide ? 64 : short ? 42 : 52 }
    var trackPadBottom: CGFloat { wide ? 26 : short ? 10 : 12 }
    var lineBottom: CGFloat { wide ? 19 : short ? 3 : 5 }
    var headGap: CGFloat { short ? 4 : 12 }
    var timelineBottom: CGFloat { max(18, safe.bottom) }
}

/// One of the web app's line icons (Assets.xcassets/icon-*)
struct Icon: View {
    var name: String
    var size: CGFloat = 18

    var body: some View {
        Image("icon-\(name)").resizable().frame(width: size, height: size).accessibilityHidden(true)
    }
}

extension View {
    /// The dark blurred pane behind search, the menu and the sheets
    func glassPane<S: InsettableShape>(_ shape: S) -> some View {
        background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Glass.scrim)
            }
        }
    }
}

struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(ease(0.25), value: configuration.isPressed)
    }
}

/// A row that lights up under the finger
struct RowStyle: ButtonStyle {
    var radius: CGFloat = 16
    var fill: Color = .clear
    var pressed: Color = Glass.row
    var stroke: Color = .clear

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .contentShape(Rectangle())
            .background(configuration.isPressed ? pressed : fill, in: shape)
            .overlay(shape.strokeBorder(stroke, lineWidth: 1))
    }
}

enum Haptic {
    @MainActor static let selection = UISelectionFeedbackGenerator()
    @MainActor static func tick() { selection.selectionChanged() }
    @MainActor static func hold() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
}

enum Format {
    static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// The local date and time at a place. t: unix seconds
    static func local(_ t: Double, offset: Double) -> DateComponents {
        utc.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: Date(timeIntervalSince1970: t + offset))
    }

    static func weekday(_ c: DateComponents) -> String { days[((c.weekday ?? 1) + 6) % 7] }
    static func month(_ c: DateComponents) -> String { months[((c.month ?? 1) + 11) % 12] }
    /// "Friday, 20 Nov"
    static func date(_ c: DateComponents) -> String { "\(weekday(c)), \(c.day ?? 1) \(month(c))" }
    static func pad(_ n: Int?) -> String { String(format: "%02d", n ?? 0) }
    static func time(_ c: DateComponents) -> String { "\(pad(c.hour)):\(pad(c.minute))" }

    static func coords(_ lat: Double, _ lon: Double) -> String {
        String(format: "%.2f°%@, %.2f°%@", abs(lat), lat >= 0 ? "N" : "S", abs(lon), lon >= 0 ? "E" : "W")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
    /// "Madrid" in "Madrid, ES"
    var city: String { (split(separator: ",").first.map(String.init) ?? self).trimmingCharacters(in: .whitespaces) }
}
