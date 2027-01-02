import WidgetKit
import CoreLocation
import HuecastCore

struct SkyEntry: TimelineEntry {
    var date: Date
    var place: Place?
    /// this hour and the next ones; empty without a forecast
    var skies: [HourSky] = []
    var unit = TempUnit.regional

    /// A tap opens the same place in the app
    var url: URL? {
        guard let place else { return nil }
        var c = URLComponents()
        c.scheme = "huecast"
        c.host = ""
        c.queryItems = [URLQueryItem(name: "lat", value: "\(place.lat)"),
                        URLQueryItem(name: "lon", value: "\(place.lon)"),
                        URLQueryItem(name: "name", value: place.label)]
        return c.url
    }
}

struct Provider: AppIntentTimelineProvider {
    /// bars on the large widget
    static let bars = 24
    /// one entry an hour, so the sky keeps moving if a refresh is late
    static let entries = 12

    func placeholder(in context: Context) -> SkyEntry { Self.sample }

    func snapshot(for configuration: PlaceIntent, in context: Context) async -> SkyEntry {
        // the widget gallery can't wait for the network
        if context.isPreview { return Self.sample }
        return await load(configuration).entries[0]
    }

    func timeline(for configuration: PlaceIntent, in context: Context) async -> Timeline<SkyEntry> {
        let (entries, fresh) = await load(configuration)
        // iOS allows a widget some 40-70 refreshes a day
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(fresh ? 30 * 60 : 15 * 60)))
    }

    /// The entries for the coming hours (always at least one), and whether
    /// the forecast is new
    private func load(_ configuration: PlaceIntent) async -> (entries: [SkyEntry], fresh: Bool) {
        let settings = WidgetSettings.saved ?? WidgetSettings()
        let now = Date()
        // where to look, best first
        let places: [Place]
        if let chosen = configuration.place?.place {
            places = [chosen]
        } else {
            places = await [Here.locate(), Here.last, settings.place].compactMap { $0 }
        }
        guard let first = places.first else { return ([SkyEntry(date: now, unit: settings.unit)], false) }

        // the app, or another widget, may have just fetched it
        if let date = ForecastStore.date(first), abs(now.timeIntervalSince(date)) < 10 * 60, let f = ForecastStore.cached(first) {
            let entries = Self.entries(f, at: first, from: now, unit: settings.unit)
            if !entries.isEmpty { return (entries, true) }
        }
        // a new widget is blank until this returns, so nothing here waits long
        if let f = await within(seconds: 10, { try? await ForecastStore.load(first) }) {
            let entries = Self.entries(f, at: first, from: now, unit: settings.unit)
            if !entries.isEmpty { return (entries, true) }
        }
        // no signal: the last forecast, for here or for where you last were
        for p in places {
            guard let f = ForecastStore.cached(p) else { continue }
            let entries = Self.entries(f, at: p, from: now, unit: settings.unit)
            if !entries.isEmpty { return (entries, false) }
        }
        return ([SkyEntry(date: now, place: first, unit: settings.unit)], false)
    }

    private static func entries(_ f: Forecast, at place: Place, from now: Date, unit: TempUnit) -> [SkyEntry] {
        let coming = f.hours(from: now.timeIntervalSince1970, count: entries)
        guard !coming.isEmpty else { return [] }
        let dates = [now] + coming.dropFirst().map { Date(timeIntervalSince1970: $0.time) }
        return dates.map { date in
            let skies = f.hours(from: date.timeIntervalSince1970, count: bars)
                .map { HourSky($0, offset: f.offset, daylight: f.daylight, clock: date) }
            return SkyEntry(date: date, place: place, skies: skies, unit: unit)
        }
    }

    /// A warm afternoon, for the widget gallery
    static let sample: SkyEntry = {
        let now = Date()
        let t = now.timeIntervalSince1970
        // pretend the clock there reads 17:30
        let offset = (17.5 * 3600 - t.truncatingRemainder(dividingBy: 86400)).rounded()
        let codes = [0, 0, 1, 2, 2, 3, 61, 61, 63, 61, 3, 2]
        let skies = (0..<bars).map { i -> HourSky in
            let time = i == 0 ? t : t - 1800 + Double(i) * 3600
            let clock = (17 + Double(i)).truncatingRemainder(dividingBy: 24)
            let hour = Hour(time: time, temp: 19 + 5 * sin((clock - 9) / 24 * .pi * 2), feels: nil,
                            code: codes[i % codes.count], isDay: Sky.isDayHour(clock), wind: 6, data: HourData(), isNow: i == 0)
            return HourSky(hour, offset: offset, daylight: [], clock: now)
        }
        return SkyEntry(date: now, place: Place(lat: 40.417, lon: -3.703, label: "Madrid, ES"), skies: skies,
                        unit: WidgetSettings.saved?.unit ?? .regional)
    }()
}

/// What the work returns, or nil when it takes too long. The work must stop
/// when it's cancelled, as network requests do
private func within<T: Sendable>(seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask { await work() }
        group.addTask {
            try? await Task.sleep(for: .seconds(seconds))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// Your location, as far as a widget may know it
enum Here {
    private static let key = "here"

    /// where this widget last found you
    static var last: Place? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    }

    /// Only asks when it's allowed: a widget can't show the permission alert
    @MainActor
    static func locate() async -> Place? {
        guard CLLocationManager().isAuthorizedForWidgetUpdates,
              let pos = try? await LocationProvider().current(timeout: 4) else { return nil }
        var p = Place(lat: pos.latitude, lon: pos.longitude, label: "")
        // the name is known when you haven't moved
        if let known = [last, WidgetSettings.saved?.place].compactMap({ $0 }).first(where: { $0.isSame(as: p) && !$0.label.isEmpty }) {
            p.label = known.label
        } else {
            let (lat, lon) = (p.lat, p.lon)
            p.label = await within(seconds: 4) { await WeatherAPI.reverseGeocode(lat: lat, lon: lon) } ?? ""
        }
        if let data = try? JSONEncoder().encode(p) { UserDefaults.standard.set(data, forKey: key) }
        return p
    }
}
