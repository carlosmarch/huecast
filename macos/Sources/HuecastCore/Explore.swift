// Explore: places where the sky is extreme right now. Port of js/explore.js.
// A fixed list of cities known for cold, heat, rain, snow, storms, fog and
// wind, plus the world capitals. Their current weather is fetched in a few
// requests and each theme ranks them live.

import Foundation

/// The current weather at one of the places
public struct PlaceNow: Codable, Hashable, Sendable {
    public var offset: Double
    public var now: Hour
    public var daylight: [SunTimes]

    public init(offset: Double, now: Hour, daylight: [SunTimes]) {
        self.offset = offset; self.now = now; self.daylight = daylight
    }
}

public enum ExploreTheme: String, CaseIterable, Identifiable, Sendable {
    case cold, hot, golden, rain, snow, storm, fog, wind

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .cold: return "Coldest"
        case .hot: return "Hottest"
        case .golden: return "Golden hour"
        case .rain: return "Rain"
        case .snow: return "Snowing"
        case .storm: return "Storms"
        case .fog: return "Fog"
        case .wind: return "Windiest"
        }
    }

    /// what to say when no place matches
    public var empty: String {
        switch self {
        case .cold, .hot, .wind: return ""
        case .golden: return "No city on the list is at golden hour right now"
        case .rain: return "No rain on the list right now"
        case .snow: return "Nowhere on the list is snowing right now"
        case .storm: return "No thunderstorms on the list right now"
        case .fog: return "No fog on the list right now"
        }
    }

    /// Higher = more extreme; nil leaves the place out. Rain, snow, fog and
    /// storms use the same steps the scene draws, so a place listed under
    /// "Rain" really rains on screen
    func score(_ h: Hour, _ levels: Levels, _ sun: SunPosition) -> Double? {
        switch self {
        case .cold: return -h.temp
        case .hot: return h.temp
        case .golden:
            // sun from 4° below to 6° above the horizon, best around 1° up
            return (-4...6).contains(sun.elevation) ? -abs(sun.elevation - 1) : nil
        case .rain:
            return levels.rain > 0 && levels.rain >= levels.snow ? Double(levels.rain) * 100 + (h.data.rain ?? 0) : nil
        case .snow: return levels.snow > 0 ? Double(levels.snow) * 100 + (h.data.snow ?? 0) : nil
        case .storm: return levels.storm > 0 ? Double(levels.storm) * 100 + (h.data.rain ?? 0) : nil
        case .fog: return levels.fog > 0 ? Double(levels.fog) * 100_000 - (h.data.vis ?? 0) : nil
        // ranked by the wind the scene draws, so the windiest list looks windiest
        case .wind: return Conditions.windSpeed(h.wind, gust: h.data.gust)
        }
    }

    func detail(_ h: Hour, _ sun: SunPosition) -> String {
        switch self {
        case .cold, .hot, .storm: return ""
        case .golden:
            let e = Int(sun.elevation.rounded())
            return "\(sun.rising ? "Sunrise" : "Sunset") · sun \(abs(e))° \(e < 0 ? "below" : "up")"
        case .rain: return h.data.rain.flatMap { $0 > 0 ? String(format: "%.1f mm/h", $0) : nil } ?? ""
        case .snow: return h.data.snow.flatMap { $0 > 0 ? String(format: "%.1f cm/h", $0) : nil } ?? ""
        case .fog: return h.data.vis.map { "\(Int($0.rounded())) m visibility" } ?? ""
        case .wind:
            let gust = h.data.gust ?? 0
            return "\(Int(h.wind.rounded())) km/h" + (gust > 0 ? " · gusts \(Int(gust.rounded()))" : "")
        }
    }
}

public struct SunPosition: Sendable {
    public var elevation: Double // degrees above the horizon
    public var rising: Bool
}

public struct RankedPlace: Identifiable, Sendable {
    public var place: SearchResult
    public var now: PlaceNow
    public var condition: String
    public var detail: String
    public var score: Double
    public var id: String { place.id }
}

public enum Explore {
    public static let places: [SearchResult] = {
        var list = extremes.map { p in
            SearchResult(name: p.0, region: p.1, label: "\(p.0), \(p.2)", lat: p.3, lon: p.4)
        }
        // capitals, minus those already on the list (within ~50 km)
        for c in cities where !list.contains(where: { abs($0.lat - c.lat) < 0.5 && abs($0.lon - c.lon) < 0.5 }) {
            list.append(SearchResult(name: c.name, region: c.country, label: c.label, lat: c.lat, lon: c.lon))
        }
        return list
    }()

    /// The places that match a theme, most extreme first.
    /// now: one per place, in `places` order (see WeatherAPI.nowMany)
    public static func rank(_ theme: ExploreTheme, _ now: [PlaceNow?], count: Int = 6) -> [RankedPlace] {
        let matches = zip(places, now).compactMap { place, n -> RankedPlace? in
            guard let n else { return nil }
            let h = n.now
            let cond = Conditions.condition(code: h.code, wind: h.wind, data: h.data)
            let sun = sunPosition(lat: place.lat, lon: place.lon, t: h.time)
            guard let score = theme.score(h, cond.levels, sun), score.isFinite else { return nil }
            return RankedPlace(place: place, now: n, condition: cond.label, detail: theme.detail(h, sun), score: score)
        }
        // equal scores keep the list's order
        return matches.enumerated()
            .sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }
            .prefix(count)
            .map(\.element)
    }

    /// Sun height above the horizon and whether it's rising, from the usual
    /// low-precision solar position formulas (~0.5° accuracy). t: unix seconds
    public static func sunPosition(lat: Double, lon: Double, t: Double) -> SunPosition {
        let rad = Double.pi / 180
        let d = (t - 946_728_000) / 86400 // days since J2000 (2000-01-01 12:00 UTC)
        let g = (357.529 + 0.98560028 * d) * rad                             // mean anomaly
        let q = 280.459 + 0.98564736 * d                                     // mean longitude
        let L = (q + 1.915 * sin(g) + 0.02 * sin(2 * g)) * rad               // ecliptic longitude
        let e = (23.439 - 0.00000036 * d) * rad                              // axial tilt
        let ra = atan2(cos(e) * sin(L), cos(L)) / rad
        let dec = asin(sin(e) * sin(L))
        let gmst = 18.697374558 + 24.06570982441908 * d                      // sidereal time, hours
        let ha = (gmst * 15 + lon - ra) * rad                                // local hour angle
        let elevation = asin(sin(lat * rad) * sin(dec) + cos(lat * rad) * cos(dec) * cos(ha)) / rad
        return SunPosition(elevation: elevation, rising: sin(ha) < 0) // negative before local noon
    }

    // name, region, country code, latitude, longitude (from js/explore.js)
    static let extremes: [(String, String, String, Double, Double)] = [
        ("Oymyakon", "Sakha, Russia", "RU", 63.46, 142.79),
        ("Yakutsk", "Sakha, Russia", "RU", 62.03, 129.73),
        ("Verkhoyansk", "Sakha, Russia", "RU", 67.55, 133.39),
        ("Norilsk", "Krasnoyarsk Krai, Russia", "RU", 69.35, 88.2),
        ("Utqiagvik", "Alaska, United States", "US", 71.29, -156.79),
        ("Fairbanks", "Alaska, United States", "US", 64.84, -147.72),
        ("Yellowknife", "Northwest Territories, Canada", "CA", 62.45, -114.37),
        ("Iqaluit", "Nunavut, Canada", "CA", 63.75, -68.52),
        ("Alert", "Nunavut, Canada", "CA", 82.5, -62.35),
        ("Longyearbyen", "Svalbard, Norway", "SJ", 78.22, 15.65),
        ("Qaanaaq", "Greenland", "GL", 77.47, -69.23),
        ("Ulaanbaatar", "Mongolia", "MN", 47.92, 106.92),
        ("Harbin", "Heilongjiang, China", "CN", 45.8, 126.53),
        ("South Pole", "Antarctica", "AQ", -89.99, 0),
        ("Vostok Station", "Antarctica", "AQ", -78.46, 106.84),
        ("McMurdo Station", "Antarctica", "AQ", -77.85, 166.67),
        ("Kuwait City", "Kuwait", "KW", 29.38, 47.99),
        ("Basra", "Iraq", "IQ", 30.51, 47.81),
        ("Ahvaz", "Khuzestan, Iran", "IR", 31.32, 48.67),
        ("Jacobabad", "Sindh, Pakistan", "PK", 28.28, 68.44),
        ("Death Valley", "California, United States", "US", 36.46, -116.87),
        ("Phoenix", "Arizona, United States", "US", 33.45, -112.07),
        ("Timbuktu", "Mali", "ML", 16.77, -3.01),
        ("Niamey", "Niger", "NE", 13.51, 2.11),
        ("Khartoum", "Sudan", "SD", 15.5, 32.56),
        ("Dallol", "Afar, Ethiopia", "ET", 14.24, 40.3),
        ("Riyadh", "Saudi Arabia", "SA", 24.71, 46.68),
        ("Mecca", "Saudi Arabia", "SA", 21.42, 39.83),
        ("Alice Springs", "Northern Territory, Australia", "AU", -23.7, 133.88),
        ("Marble Bar", "Western Australia, Australia", "AU", -21.17, 119.75),
        ("Mawsynram", "Meghalaya, India", "IN", 25.3, 91.58),
        ("Mumbai", "Maharashtra, India", "IN", 19.08, 72.88),
        ("Dhaka", "Bangladesh", "BD", 23.81, 90.41),
        ("Quibdó", "Chocó, Colombia", "CO", 5.69, -76.66),
        ("Maracaibo", "Zulia, Venezuela", "VE", 10.65, -71.64),
        ("Manaus", "Amazonas, Brazil", "BR", -3.12, -60.02),
        ("Belém", "Pará, Brazil", "BR", -1.46, -48.49),
        ("Monrovia", "Liberia", "LR", 6.3, -10.8),
        ("Douala", "Littoral, Cameroon", "CM", 4.05, 9.77),
        ("Kampala", "Uganda", "UG", 0.35, 32.58),
        ("Singapore", "Singapore", "SG", 1.35, 103.82),
        ("Kuala Lumpur", "Malaysia", "MY", 3.14, 101.69),
        ("Bogor", "West Java, Indonesia", "ID", -6.6, 106.8),
        ("Padang", "West Sumatra, Indonesia", "ID", -0.95, 100.35),
        ("Manila", "Philippines", "PH", 14.6, 120.98),
        ("Hong Kong", "Hong Kong", "HK", 22.32, 114.17),
        ("Darwin", "Northern Territory, Australia", "AU", -12.46, 130.84),
        ("Hilo", "Hawaii, United States", "US", 19.72, -155.08),
        ("Miami", "Florida, United States", "US", 25.76, -80.19),
        ("Kolkata", "West Bengal, India", "IN", 22.57, 88.36),
        ("Lagos", "Nigeria", "NG", 6.52, 3.38),
        ("Bukavu", "South Kivu, DR Congo", "CD", -2.51, 28.86),
        ("São Paulo", "Brazil", "BR", -23.55, -46.63),
        ("Brisbane", "Queensland, Australia", "AU", -27.47, 153.03),
        ("Tampa", "Florida, United States", "US", 27.95, -82.46),
        ("Bergen", "Vestland, Norway", "NO", 60.39, 5.32),
        ("Ketchikan", "Alaska, United States", "US", 55.34, -131.64),
        ("Milford Sound", "Southland, New Zealand", "NZ", -44.67, 167.93),
        ("Aomori", "Aomori, Japan", "JP", 40.82, 140.74),
        ("Sapporo", "Hokkaido, Japan", "JP", 43.06, 141.35),
        ("Buffalo", "New York, United States", "US", 42.89, -78.88),
        ("Quebec City", "Quebec, Canada", "CA", 46.81, -71.21),
        ("Valdez", "Alaska, United States", "US", 61.13, -146.35),
        ("Tromsø", "Troms, Norway", "NO", 69.65, 18.96),
        ("Murmansk", "Murmansk Oblast, Russia", "RU", 68.97, 33.07),
        ("Zermatt", "Valais, Switzerland", "CH", 46.02, 7.75),
        ("Ushuaia", "Tierra del Fuego, Argentina", "AR", -54.8, -68.3),
        ("Anchorage", "Alaska, United States", "US", 61.22, -149.9),
        ("Whitehorse", "Yukon, Canada", "CA", 60.72, -135.06),
        ("Kiruna", "Lapland, Sweden", "SE", 67.86, 20.23),
        ("Arkhangelsk", "Arkhangelsk Oblast, Russia", "RU", 64.54, 40.54),
        ("Vorkuta", "Komi, Russia", "RU", 67.5, 64.05),
        ("Magadan", "Magadan Oblast, Russia", "RU", 59.57, 150.8),
        ("Petropavlovsk-Kamchatsky", "Kamchatka, Russia", "RU", 53.02, 158.65),
        ("Chamonix", "Haute-Savoie, France", "FR", 45.92, 6.87),
        ("Leh", "Ladakh, India", "IN", 34.15, 77.58),
        ("Lhasa", "Tibet, China", "CN", 29.65, 91.13),
        ("San Francisco", "California, United States", "US", 37.77, -122.42),
        ("Lima", "Peru", "PE", -12.05, -77.04),
        ("Chongqing", "China", "CN", 29.56, 106.55),
        ("Milan", "Lombardy, Italy", "IT", 45.46, 9.19),
        ("St. John's", "Newfoundland, Canada", "CA", 47.56, -52.71),
        ("Mount Washington", "New Hampshire, United States", "US", 44.27, -71.3),
        ("Wellington", "New Zealand", "NZ", -41.29, 174.78),
        ("Punta Arenas", "Magallanes, Chile", "CL", -53.16, -70.91),
        ("Stanley", "Falkland Islands", "FK", -51.7, -57.85),
        ("Port-aux-Français", "Kerguelen Islands", "TF", -49.35, 70.22),
        ("Commonwealth Bay", "Antarctica", "AQ", -67, 142.66),
        ("Tórshavn", "Faroe Islands", "FO", 62.01, -6.77),
        ("Reykjavík", "Iceland", "IS", 64.15, -21.94),
    ]
}

// MARK: - Current weather for many places

extension WeatherAPI {
    /// In batches of 100 so URLs stay short. One per place, in the same
    /// order; nil for places whose batch failed. Throws if all of them did
    public static func nowMany(_ places: [SearchResult]) async throws -> [PlaceNow?] {
        let batches = stride(from: 0, to: places.count, by: 100).map { Array(places[$0..<min($0 + 100, places.count)]) }
        let results = await withTaskGroup(of: (Int, Result<[PlaceNow?], Error>).self) { group in
            for (i, batch) in batches.enumerated() {
                group.addTask {
                    do { return (i, .success(try await nowBatch(batch))) } catch { return (i, .failure(error)) }
                }
            }
            var all: [Int: Result<[PlaceNow?], Error>] = [:]
            for await (i, r) in group { all[i] = r }
            return all
        }
        var out: [PlaceNow?] = []
        var firstError: Error?
        var anyWorked = false
        for (i, batch) in batches.enumerated() {
            switch results[i] {
            case .success(let list)?: anyWorked = true; out += list
            case .failure(let error)?: firstError = firstError ?? error; fallthrough
            default: out += Array(repeating: nil, count: batch.count)
            }
        }
        if !anyWorked, let firstError { throw firstError }
        return out
    }

    private static func nowBatch(_ places: [SearchResult]) async throws -> [PlaceNow?] {
        let data = try await get(forecastURL, [
            "latitude": places.map { "\($0.lat)" }.joined(separator: ","),
            "longitude": places.map { "\($0.lon)" }.joined(separator: ","),
            "current": "temperature_2m,weather_code,is_day,wind_speed_10m,wind_gusts_10m,rain,showers,snowfall,visibility,cloud_cover,cloud_cover_low,cloud_cover_mid",
            "daily": "sunrise,sunset",
            "forecast_days": "1",
            "timezone": places.map { _ in "auto" }.joined(separator: ","),
            "timeformat": "unixtime",
        ])
        let list = try parseNow(data)
        return places.indices.map { $0 < list.count ? list[$0] : nil }
    }

    /// Public for tests
    public static func parseNow(_ data: Data) throws -> [PlaceNow?] {
        // a single place comes back as an object, several as an array
        let decoder = JSONDecoder()
        let list = try (try? decoder.decode([NowResponse].self, from: data)) ?? [decoder.decode(NowResponse.self, from: data)]
        return list.map { r in
            guard let c = r.current, let temp = c.temperature_2m else { return nil }
            let rain = c.rain == nil && c.showers == nil ? nil : (c.rain ?? 0) + (c.showers ?? 0)
            let daylight = zip(r.daily?.sunrise ?? [], r.daily?.sunset ?? []).compactMap { a, b -> SunTimes? in
                guard let a, let b else { return nil }
                return SunTimes(rise: a, set: b)
            }
            let now = Hour(time: c.time ?? Date().timeIntervalSince1970, temp: temp, feels: nil, code: c.weather_code ?? 0,
                           isDay: (c.is_day ?? 1) != 0, wind: c.wind_speed_10m ?? 0,
                           data: HourData(rain: rain, snow: c.snowfall, vis: c.visibility, gust: c.wind_gusts_10m,
                                          cloud: c.cloud_cover, lowCloud: thick(c.cloud_cover_low, c.cloud_cover_mid)),
                           isNow: true)
            return PlaceNow(offset: r.utc_offset_seconds ?? 0, now: now, daylight: daylight)
        }
    }
}

struct NowResponse: Decodable {
    struct Current: Decodable {
        var time: Double?
        var temperature_2m: Double?
        var weather_code: Int?
        var is_day: Int?
        var wind_speed_10m: Double?
        var wind_gusts_10m: Double?
        var rain: Double?
        var showers: Double?
        var snowfall: Double?
        var visibility: Double?
        var cloud_cover: Double?
        var cloud_cover_low: Double?
        var cloud_cover_mid: Double?
    }
    struct Daily: Decodable {
        var sunrise: [Double?]?
        var sunset: [Double?]?
    }
    var utc_offset_seconds: Double?
    var current: Current?
    var daily: Daily?
}
