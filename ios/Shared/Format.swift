import Foundation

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
