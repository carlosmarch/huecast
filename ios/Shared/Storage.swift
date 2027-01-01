import Foundation
import HuecastCore

enum TempUnit: String, Codable {
    case c = "C", f = "F"

    static var regional: TempUnit {
        ["US", "LR", "MM"].contains(Locale.current.region?.identifier ?? "") ? .f : .c
    }

    func value(_ celsius: Double) -> Int { Int((self == .f ? celsius * 9 / 5 + 32 : celsius).rounded()) }
}

/// What the app tells its widgets, through the app group. Without the group
/// (an unsigned build) the widgets still work, with the region's units and
/// no pins
struct WidgetSettings: Codable, Equatable {
    var unit = TempUnit.regional
    /// where the app last located you
    var place: Place?
    var pins: [Place] = []

    private static let key = "widget"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: "group.app.huecast.ios") }

    static var saved: WidgetSettings? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSettings.self, from: $0) }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { Self.defaults?.set(data, forKey: Self.key) }
    }
}

enum ForecastStore {
    private static func file(_ p: Place) -> URL {
        URL.cachesDirectory.appending(path: String(format: "forecast_%.2f_%.2f.json", p.lat, p.lon))
    }

    /// The network first; offline, the last forecast for the place
    static func load(_ p: Place) async throws -> Forecast {
        do {
            let f = try await WeatherAPI.forecast(lat: p.lat, lon: p.lon)
            try? JSONEncoder().encode(f).write(to: file(p), options: .atomic)
            return f
        } catch let error as URLError where error.code != .cancelled {
            if let f = cached(p) { return f }
            throw error
        }
    }

    static func cached(_ p: Place) -> Forecast? {
        (try? Data(contentsOf: file(p))).flatMap { try? JSONDecoder().decode(Forecast.self, from: $0) }
    }
}
