import SwiftUI
import HuecastCore

/// Everything the sky shows for one forecast hour. Shared by the big sky
/// and the timeline bars, so each bar is a small copy of that hour's sky
struct HourSky: Equatable {
    var hour: Hour
    var local: DateComponents // local time at the location
    var skyHour: Double
    var condition: Condition
    var timeColor: RGB
    var tempColor: RGB

    var luminance: Double { Palette.luminance(Palette.mix(timeColor, tempColor)) }

    init(_ h: Hour, offset: Double, daylight: [SunTimes], clock: Date) {
        let t = h.isNow ? clock.timeIntervalSince1970 : h.time
        hour = h
        local = Format.local(t, offset: offset)
        let clockHour = Double(local.hour ?? 0) + Double(local.minute ?? 0) / 60
        // the colours follow the real sunrise and sunset, not the clock
        skyHour = Sky.skyHour(clockHour, t: t, daylight: daylight)
        condition = Conditions.condition(code: h.code, wind: h.wind, data: h.data)
        let c = Palette.skyColors(hour: skyHour, temp: h.temp, isDay: h.isDay, fx: condition.fx)
        timeColor = c.time
        tempColor = c.temp
    }

    var scene: SceneState {
        let base = Sky.stars(hour: skyHour)
        let stars = hour.isDay ? 0 : (base == 0 ? 40 : base)
        return SceneState(fx: condition.fx, stars: condition.fx.clouds > 10 ? stars / 4 : stars, timeColor: timeColor)
    }

    func sun(edge: Bool) -> SunState {
        let halo = (Conditions.iceHalo(temp: hour.temp, levels: condition.levels) * 10).rounded() / 10
        if !hour.isDay { return SunState(kind: .moon, halo: halo) }
        // a sun behind clouds or fog doesn't shine or pulse
        let veil = condition.fx.veil
        return SunState(kind: .sun, veiled: veil, intensity: veil ? .none : Sky.sunIntensity(hour.temp), halo: halo, edge: edge)
    }
}

enum TempUnit: String { case c = "C", f = "F" }

enum Status: Equatable {
    case locating, loading, ready
    case failed(String, detail: String)
}

/// full · clean (no buttons) · wallpaper (only the sky and the circle)
enum ViewMode: String { case full, clean, wallpaper }

/// A pinned place, or a saved scene
struct Pin: Codable, Hashable, Identifiable {
    struct Scene: Codable, Hashable {
        var id: String
        var from: String, to: String // its sky, for the row in search
        var forecast: Forecast
        var selected: Int
        var time: String, temp: Double, cond: String
    }

    var name: String
    var region: String
    var label: String
    var lat: Double
    var lon: Double
    var scene: Scene?

    var id: String { scene.map { "scene:\($0.id)" } ?? String(format: "%.2f,%.2f", lat, lon) }

    init(name: String, region: String, label: String, lat: Double, lon: Double, scene: Scene? = nil) {
        self.name = name; self.region = region; self.label = label
        self.lat = lat; self.lon = lon; self.scene = scene
    }

    init(_ r: SearchResult) { self.init(name: r.name, region: r.region, label: r.label, lat: r.lat, lon: r.lon) }

    init(_ p: Place) {
        let rest = p.label.split(separator: ",").dropFirst().joined(separator: ",")
        self.init(name: p.label.city, region: rest.trimmingCharacters(in: .whitespaces), label: p.label, lat: p.lat, lon: p.lon)
    }

    var place: Place { Place(lat: lat, lon: lon, label: label) }
}

@MainActor
@Observable
final class AppModel {
    enum Demo { case none, demo, saved }

    var place: Place?
    private(set) var forecast: Forecast?
    /// the hours on the timeline, ready to draw
    private(set) var skies: [HourSky] = []
    /// the day on the timeline (its start time), nil for the next 24 hours
    private(set) var viewDay: Double?
    private(set) var selected = 0
    private(set) var status: Status = .locating
    private(set) var demo = Demo.none
    /// +1 / -1 while scrubbing: the direction the numbers roll
    private(set) var rollDirection = 0
    private(set) var clock = Date()

    var mode = ViewMode.full {
        didSet {
            guard mode != oldValue else { return }
            Analytics.track("change_view", ["mode": mode.rawValue])
            if mode != .full { showMenu = false } else { retryTask?.cancel() }
        }
    }
    var unit: TempUnit = AppModel.savedUnit {
        didSet {
            guard unit != oldValue else { return }
            UserDefaults.standard.set(unit.rawValue, forKey: Keys.unit)
            rollDirection = 0
            Analytics.track("change_units", ["unit": unit.rawValue])
        }
    }
    private(set) var pins: [Pin] = AppModel.load([Pin].self, Keys.pins) ?? [] {
        didSet { AppModel.save(pins, Keys.pins) }
    }

    // overlays
    var showMenu = false
    var showSearch = false
    var showExtremes = false
    var showDays = false
    var showHow = false
    private(set) var toast: String?

    // explore
    var exploreTheme = ExploreTheme.cold
    private(set) var exploreNow: [PlaceNow?]?
    private(set) var exploreFailed = false

    @ObservationIgnored var isActive = true
    @ObservationIgnored private var lastLoad = Date.distantPast
    @ObservationIgnored private var exploreTime = Date.distantPast
    @ObservationIgnored private var explorePending: Task<Void, Never>?
    @ObservationIgnored private var diceBusy = false
    @ObservationIgnored private var lastDiceTheme: ExploreTheme?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private lazy var location = LocationProvider()

    static let refreshEvery: TimeInterval = 15 * 60

    enum Keys {
        static let unit = "unit", pins = "pins", place = "place"
    }

    // MARK: - Derived

    var hours: [Hour] {
        guard let f = forecast else { return [] }
        if let viewDay, let day = f.days.first(where: { $0.time == viewDay }) { return day.hours }
        return f.next
    }

    var current: HourSky? { skies.indices.contains(selected) ? skies[selected] : skies.last }

    var range: (min: Double, max: Double) {
        let t = skies.map(\.hour.temp)
        return (t.min() ?? 0, t.max() ?? 0)
    }

    var isReady: Bool { status == .ready }
    var hasDays: Bool { demo == .none && isReady && forecast?.days.isEmpty == false }
    var anyOverlay: Bool { showMenu || showSearch || showExtremes || showDays || showHow }

    func toUnit(_ celsius: Double) -> Int { Int((unit == .f ? celsius * 9 / 5 + 32 : celsius).rounded()) }

    func sky(for h: Hour) -> HourSky {
        HourSky(h, offset: forecast?.offset ?? 0, daylight: forecast?.daylight ?? [], clock: clock)
    }

    private func rebuild() {
        clock = Date()
        skies = hours.map(sky(for:))
        selected = min(selected, max(skies.count - 1, 0))
    }

    /// "Now · 21°", "14:00 · 18°". The temperature is the big number above;
    /// the bar shows what it feels like
    var hourLabel: String {
        guard let cur = current else { return "Now" }
        let feels = cur.hour.feels.map { " · \(toUnit($0))°" } ?? ""
        return hourName(cur) + feels
    }

    private func hourName(_ s: HourSky) -> String { s.hour.isNow ? "Now" : "\(Format.pad(s.local.hour)):00" }

    // MARK: - Opening

    func start() {
        guard !started else { return }
        started = true
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await self?.tick()
            }
        }
        // `-query "demo&code=95&temp=24"`: the web app's URL options, for tests
        if let q = Self.argument("-query"), open(query: q) { return }
        Analytics.track("app_open", ["via": "location"])
        locate(initial: true)
    }

    static func argument(_ name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// huecast://?lat=40.4&lon=-3.7&name=Madrid, with the same options as
    /// https://huecast.app/: lat/lon/name, city=random, wallpaper, demo
    func open(url: URL) {
        guard let q = url.query(percentEncoded: true) else { return }
        started = true
        closeOverlays()
        if !open(query: q), forecast == nil { locate(initial: true) }
    }

    @discardableResult
    private func open(query: String) -> Bool {
        var c = URLComponents()
        c.percentEncodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.union(CharacterSet(charactersIn: "%")))
        var params: [String: String] = [:]
        for item in c.queryItems ?? [] { params[item.name] = item.value ?? "" }

        if let w = params["wallpaper"] { mode = w == "info" ? .clean : .wallpaper }
        if params["demo"] != nil { startDemo(params); return true }
        if let lat = params["lat"].flatMap(Double.init), let lon = params["lon"].flatMap(Double.init),
           abs(lat) <= 90, abs(lon) <= 180 {
            Analytics.track("app_open", ["via": "link"])
            open(Place(lat: lat, lon: lon, label: params["name"] ?? ""))
            return true
        }
        if params["city"] == "random" {
            Analytics.track("app_open", ["via": "random"])
            openRandomCity()
            return true
        }
        return false
    }

    private func closeOverlays() {
        showMenu = false; showSearch = false; showExtremes = false; showDays = false; showHow = false
    }

    // MARK: - Loading

    private static let locating = "Locating…"

    func locate(initial: Bool = false) {
        let locating = Self.locating
        if forecast == nil { status = .locating } else { showToast(locating, seconds: 15) }
        loadTask?.cancel()
        loadTask = Task {
            do {
                let pos = try await location.current()
                guard !Task.isCancelled else { return }
                Analytics.track("locate", ["result": "ok", "initial": initial ? "yes" : "no"])
                if toast == locating { toast = nil }
                await load(Place(lat: pos.latitude, lon: pos.longitude, label: ""), remember: true)
            } catch {
                guard !Task.isCancelled else { return }
                Analytics.track("locate", ["result": "unavailable", "initial": initial ? "yes" : "no"])
                if initial, let saved = Self.load(Place.self, Keys.place) {
                    await load(saved)
                } else {
                    showToast(initial ? "No location · random city" : "Location unavailable")
                    if initial { await load(randomCity()) }
                }
            }
        }
    }

    func open(_ place: Place) {
        if toast == Self.locating { toast = nil }
        loadTask?.cancel()
        loadTask = Task { await load(place) }
    }

    func openRandomCity() { open(randomCity()) }

    func retry() {
        if let place { open(place) } else { locate(initial: true) }
    }

    private func randomCity() -> Place {
        let here = place?.label.city
        let c = cities.filter { $0.name != here }.randomElement() ?? cities[0]
        return Place(lat: c.lat, lon: c.lon, label: c.label)
    }

    private func load(_ newPlace: Place, remember: Bool = false) async {
        retryTask?.cancel()
        demo = .none
        place = newPlace
        status = .loading
        do {
            async let forecastResult = Self.fetch(newPlace)
            async let nameResult = Self.name(for: newPlace)
            let (f, label) = try await (forecastResult, nameResult)
            guard !Task.isCancelled, place == newPlace else { return } // a newer request won
            let p = Place(lat: newPlace.lat, lon: newPlace.lon, label: label)
            place = p
            forecast = f
            viewDay = nil
            selected = 0
            rollDirection = 0
            lastLoad = Date()
            rebuild()
            status = .ready
            if remember { Self.save(p, Keys.place) }
        } catch {
            guard !Task.isCancelled, place == newPlace else { return }
            let offline = [URLError.Code.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]
                .contains((error as? URLError)?.code)
            let message = offline ? "offline" : "no signal"
            Analytics.track("app_error", ["kind": message])
            status = .failed(message, detail: String(error.localizedDescription.prefix(120)))
            // a wallpaper has no one to tap Retry, so try again on its own
            if mode != .full {
                retryTask = Task {
                    try? await Task.sleep(for: .seconds(60))
                    if !Task.isCancelled { retry() }
                }
            }
        }
    }

    /// The network first; offline, the last forecast for the place
    nonisolated private static func fetch(_ p: Place) async throws -> Forecast {
        let file = URL.cachesDirectory.appending(path: String(format: "forecast_%.2f_%.2f.json", p.lat, p.lon))
        do {
            let f = try await WeatherAPI.forecast(lat: p.lat, lon: p.lon)
            try? JSONEncoder().encode(f).write(to: file, options: .atomic)
            return f
        } catch let error as URLError where error.code != .cancelled {
            if let data = try? Data(contentsOf: file), let f = try? JSONDecoder().decode(Forecast.self, from: data) { return f }
            throw error
        }
    }

    /// The place's own label, its name from the coordinates, or the coordinates
    nonisolated private static func name(for p: Place) async -> String {
        if !p.label.isEmpty { return p.label }
        let name = await WeatherAPI.reverseGeocode(lat: p.lat, lon: p.lon)
        if !name.isEmpty { return name }
        // offline: the last place, if it's this one
        if let saved = load(Place.self, Keys.place), saved.isSame(as: p) { return saved.label }
        return Format.coords(p.lat, p.lon)
    }

    /// Every minute, so the sky follows the clock
    private func tick() async {
        guard isActive, isReady, demo != .saved else { return }
        if demo == .none, Date().timeIntervalSince(lastLoad) >= Self.refreshEvery { await refresh() }
        else if selected == 0, viewDay == nil { rollDirection = 0; rebuild() }
    }

    func becameActive() {
        guard started else { return }
        Task { await tick() }
    }

    private func refresh() async {
        guard let p = place, demo == .none else { return }
        lastLoad = Date()
        guard let f = try? await WeatherAPI.forecast(lat: p.lat, lon: p.lon), place == p, demo == .none, isReady else { return }
        forecast = f
        // the day being viewed is gone: back to the next 24 hours
        if let viewDay, !f.days.contains(where: { $0.time == viewDay }) { self.viewDay = nil }
        rollDirection = 0
        rebuild()
    }

    // MARK: - Timeline

    func select(_ i: Int) {
        guard isReady, !skies.isEmpty else { return }
        let i = min(max(i, 0), skies.count - 1)
        guard i != selected else { return }
        rollDirection = i > selected ? 1 : -1
        selected = i
    }

    func showDay(_ time: Double?) {
        guard let f = forecast, time != viewDay else { return }
        Analytics.track("select_day", ["index": f.days.firstIndex { $0.time == time }.map { $0 + 1 } ?? 0])
        viewDay = time
        rollDirection = 0
        selected = 0
        rebuild()
        guard let time else { return }
        // a day opens at midday, the next 24 hours at now
        selected = skies.firstIndex { $0.local.hour == 12 } ?? 0
        showToast("\(Format.weekday(Format.local(time, offset: f.offset))) · hold to go back", seconds: 2.5)
    }

    func openDays() {
        guard hasDays, !showDays else { return }
        showMenu = false
        showDays = true
        Analytics.track("open_days")
    }

    // MARK: - Explore and the dice

    @discardableResult
    func loadExplore() -> Task<Void, Never> {
        if let explorePending { return explorePending }
        if exploreNow != nil, Date().timeIntervalSince(exploreTime) < Self.refreshEvery { return Task {} }
        exploreFailed = false
        let task = Task {
            do {
                exploreNow = try await WeatherAPI.nowMany(Explore.places)
                exploreTime = Date()
            } catch {
                exploreFailed = exploreNow == nil
            }
            explorePending = nil
        }
        explorePending = task
        return task
    }

    /// A theme's most extreme places right now, minus the one on screen
    func extremes(_ theme: ExploreTheme) -> [RankedPlace] {
        guard let exploreNow else { return [] }
        let here = place.map { Pin($0).id }
        return Explore.rank(theme, exploreNow, count: 3).filter { Pin($0.place).id != here }
    }

    private func go(to theme: ExploreTheme) -> Bool {
        guard let p = extremes(theme).randomElement() else { return false }
        lastDiceTheme = theme
        Analytics.track("roll_dice", ["theme": theme.id])
        showToast("\(theme.name) right now · \(p.place.name)")
        open(p.place.place)
        return true
    }

    private func withDice(_ then: @escaping @MainActor () -> Void) {
        guard !diceBusy else { return }
        diceBusy = true
        Task {
            await loadExplore().value
            diceBusy = false
            then()
        }
    }

    /// A random theme, then one of its most extreme places; a random
    /// capital when the live data can't be fetched
    func rollDice() {
        if demo == .demo { startDemo([:]); return }
        withDice { [self] in
            if exploreNow == nil { Analytics.track("roll_dice", ["theme": "capital"]); openRandomCity(); return }
            let themes = ExploreTheme.allCases.filter { $0 != lastDiceTheme }.shuffled()
            if !themes.contains(where: go(to:)) { openRandomCity() }
        }
    }

    func rollDice(_ theme: ExploreTheme) {
        withDice { [self] in
            if exploreNow == nil { showToast("Explore unavailable") }
            else if !go(to: theme) { showToast(theme.empty.isEmpty ? "No \(theme.name.lowercased()) right now" : theme.empty) }
        }
    }

    func openExtremes() {
        guard demo != .demo, !showExtremes else { return }
        showMenu = false
        showExtremes = true
        loadExplore()
    }

    func openSearch() {
        showMenu = false
        showSearch = true
        Analytics.track("open_search")
        loadExplore()
    }

    // MARK: - Pins and scenes

    /// The place on screen as something to pin (not a demo or a scene)
    var currentPin: Pin? {
        guard isReady, demo == .none, let place else { return nil }
        return Pin(place)
    }

    func isPinned(_ p: Pin) -> Bool { pins.contains { $0.id == p.id } }

    /// Returns whether it's pinned now
    @discardableResult
    func togglePin(_ p: Pin) -> Bool {
        if let i = pins.firstIndex(where: { $0.id == p.id }) { pins.remove(at: i); return false }
        pins.append(p)
        return true
    }

    func togglePinHere() {
        guard let p = currentPin else { return }
        let on = togglePin(p)
        Analytics.track(on ? "pin" : "unpin", ["from": "menu"])
        showToast("\(on ? "Pinned" : "Unpinned") \(p.name)")
    }

    /// Keep this place, hour and forecast, to reopen from search
    func saveScene() {
        guard isReady, let cur = current, let place, let f = forecast else { return }
        // "now" becomes the moment it was saved
        let now = clock.timeIntervalSince1970.rounded(.down)
        let frozen = hours.map { h -> Hour in
            var h = h
            if h.isNow { h.time = now; h.isNow = false }
            return h
        }
        let t = cur.hour.isNow ? now : cur.hour.time
        let scene = Pin.Scene(id: String(format: "%@|%.0f|%d|%.1f", place.label, (t / 60).rounded(.down), cur.hour.code, cur.hour.temp),
                              from: cur.timeColor.hex, to: cur.tempColor.hex,
                              forecast: Forecast(offset: f.offset, next: frozen, days: [], daylight: f.daylight),
                              selected: selected,
                              time: Format.time(cur.local), temp: cur.hour.temp, cond: cur.condition.label)
        let pin = Pin(name: place.label.city, region: "", label: place.label, lat: place.lat, lon: place.lon, scene: scene)
        if isPinned(pin) { showToast("Already saved"); return }
        togglePin(pin)
        Analytics.track("save_scene")
        showToast("Scene saved · find it in search")
    }

    func pick(_ p: Pin, from: String) {
        var params = ["from": from]
        if from == "explore" { params["theme"] = exploreTheme.id }
        Analytics.track("select_place", params)
        showSearch = false
        if let s = p.scene {
            show(s.forecast, selected: s.selected, place: p.place, demo: .saved)
        } else {
            open(p.place)
        }
    }

    // MARK: - Demo: fake weather, no network, like the web app's ?demo

    /// demo&code=95&temp=24&hour=22&wind=40, plus the measured amounts
    /// rain, snow, vis, gust, cloud and lowCloud. Missing values are random
    private func startDemo(_ params: [String: String]) {
        let num = { (k: String) in params[k].flatMap(Double.init) }
        let code = num("code").map { Int($0) } ?? Conditions.codes.randomElement()!
        let temp = num("temp") ?? Double.random(in: -8...37).rounded()
        let hour = num("hour") ?? Double.random(in: 0..<24)
        let wind = num("wind") ?? Double.random(in: 0..<40)
        let data = HourData(rain: num("rain"), snow: num("snow"), vis: num("vis"), gust: num("gust"),
                            cloud: num("cloud"), lowCloud: num("lowCloud"))

        // pretend the location's clock reads `hour` right now
        let now = Date().timeIntervalSince1970
        let offset = (hour * 3600 - now.truncatingRemainder(dividingBy: 86400)).rounded()
        let start = (floor(now / 3600) + 1) * 3600
        let localHour = { (t: Double) in Double(Format.local(t, offset: offset).hour ?? 0) }
        let isDay = { (t: Double) in Sky.isDayHour(localHour(t)) }

        var next = [Hour(time: now, temp: temp, feels: nil, code: code, isDay: params["day"].map { $0 == "1" } ?? isDay(now),
                         wind: wind, data: data, isNow: true)]
        for i in 0..<24 {
            let t = start + Double(i) * 3600
            next.append(Hour(time: t,
                             temp: temp + sin((localHour(t) - 9) / 24 * .pi * 2) * 4 - 2 + Double.random(in: 0..<1),
                             feels: nil,
                             code: i < 6 ? code : Conditions.codes.randomElement()!,
                             isDay: isDay(t), wind: wind, data: i < 6 ? data : HourData()))
        }
        let label = params["name"].flatMap { $0.isEmpty ? nil : $0 } ?? cities.randomElement()!.label
        show(Forecast(offset: offset, next: next, days: [], daylight: []), selected: 0,
             place: Place(lat: 0, lon: 0, label: label), demo: .demo)
    }

    private func show(_ f: Forecast, selected i: Int, place p: Place, demo d: Demo) {
        loadTask?.cancel()
        demo = d
        place = p
        forecast = f
        viewDay = nil
        rollDirection = 0
        selected = i
        rebuild()
        status = .ready
    }

    /// The line at the bottom in demo mode
    var demoLog: String? {
        guard demo == .demo, isReady, let c = current else { return nil }
        return "demo · hour \(Format.pad(c.local.hour)) · \(Int(c.hour.temp.rounded()))°C · code \(c.hour.code) · \(c.condition.label) · wind \(Int(c.hour.wind.rounded())) km/h"
    }

    // MARK: - Words to share

    /// "Light rain, 12°C in London, GB at 18:00 on Friday"
    var shareText: String {
        guard let cur = current, let place else { return "Huecast" }
        let day = viewDay == nil ? "" : " on \(Format.weekday(cur.local))"
        let when = cur.hour.isNow ? "" : " at \(hourName(cur))\(day)"
        return "\(cur.condition.label.capitalizedFirst), \(toUnit(cur.hour.temp))°\(unit.rawValue) in \(place.label)\(when)"
    }

    var shareLink: URL {
        var c = URLComponents(string: "https://huecast.app/")!
        if let p = place, demo != .demo {
            c.queryItems = [URLQueryItem(name: "lat", value: String(format: "%.3f", p.lat)),
                            URLQueryItem(name: "lon", value: String(format: "%.3f", p.lon)),
                            URLQueryItem(name: "name", value: p.label)]
        }
        return c.url!
    }

    /// huecast-madrid-2026-11-20-1405.png
    var pictureName: String {
        let folded = (place?.label.city ?? "huecast").folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let city = folded.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
        let c = Format.local(Date().timeIntervalSince1970, offset: forecast?.offset ?? 0)
        return "huecast-\(city)-\(c.year ?? 0)-\(Format.pad(c.month))-\(Format.pad(c.day))-\(Format.pad(c.hour))\(Format.pad(c.minute)).png"
    }

    func toggleUnit() { unit = unit == .c ? .f : .c }

    func showToast(_ text: String, seconds: Double = 3.5) {
        toast = text
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { toast = nil }
        }
    }

    // MARK: - Storage (this device only)

    private static var savedUnit: TempUnit {
        if let u = TempUnit(rawValue: UserDefaults.standard.string(forKey: Keys.unit) ?? "") { return u }
        return ["US", "LR", "MM"].contains(Locale.current.region?.identifier ?? "") ? .f : .c
    }

    nonisolated private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    nonisolated private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}
