import XCTest
@testable import HuecastCore

/// Expected values come from js/explore.js run on the same made-up weather
final class ExploreTests: XCTestCase {
    static let t0 = 1_767_225_600.0

    func testPlaces() {
        XCTAssertEqual(Explore.places.count, 300)
        XCTAssertEqual(Explore.places[0].label, "Oymyakon, RU")
    }

    func testSunPosition() {
        let madrid = Explore.sunPosition(lat: 40.42, lon: -3.7, t: Self.t0 + 3600 * 8)
        XCTAssertEqual(madrid.elevation, 2.735659291927625, accuracy: 1e-6)
        XCTAssertTrue(madrid.rising)
        let sydney = Explore.sunPosition(lat: -33.9, lon: 151.2, t: Self.t0 + 3600 * 20)
        XCTAssertEqual(sydney.elevation, 12.770469894760698, accuracy: 1e-6)
    }

    func testRanking() {
        let codes = [0, 1, 2, 3, 45, 51, 63, 71, 75, 95, 99, 82]
        let now = Explore.places.indices.map { i -> PlaceNow? in
            if i % 17 == 5 { return nil }
            let code = codes[i % 12]
            let rains = (51..<70).contains(code) || code >= 80
            let data = HourData(rain: rains ? Double(i % 29) / 2 : 0,
                                snow: (71..<80).contains(code) ? Double(i % 23) / 3 : 0,
                                vis: code == 45 ? Double(i * 11 % 900) : 20000,
                                gust: Double(i * 7 % 110))
            return PlaceNow(offset: 0, now: Hour(time: Self.t0, temp: Double(i * 37 % 600) / 10 - 20, feels: nil, code: code,
                                                 isDay: i % 2 == 0, wind: Double(i * 13 % 70), data: data), daylight: [])
        }
        let expected = """
            cold|Oymyakon~|Yamoussoukro~|Tashkent~|Zermatt~|Lilongwe~|Phnom Penh~
            hot|Amsterdam~|St. John's~|Addis Ababa~|Kuwait City~|El Aaiún~|Saint Peter Port~
            golden|Mexico City~Sunset · sun 1° up|Chongqing~Sunrise · sun 1° up|Stanley~Sunset · sun 1° up|Valdez~Sunset · sun 2° up|Anchorage~Sunset · sun 3° up|Whitehorse~Sunset · sun 1° below
            rain|Milford Sound~14.0 mm/h|Athens~14.0 mm/h|Riga~14.0 mm/h|Minsk~13.5 mm/h|Kinshasa~13.5 mm/h|Vientiane~13.5 mm/h
            snow|Whitehorse~7.3 cm/h|King Edward Point~7.3 cm/h|Manila~7.0 cm/h|Anchorage~7.0 cm/h|Death Valley~6.7 cm/h|Padang~6.7 cm/h
            storm|Riga~|Moroni~|Funafuti~|Mount Washington~|Papeete~|Yerevan~
            fog|Utqiagvik~44 m visibility|Tórshavn~68 m visibility|Gibraltar~92 m visibility|Sao Tome~116 m visibility|Kuwait City~176 m visibility|Algiers~200 m visibility
            wind|Padang~69 km/h · gusts 81|Bridgetown~69 km/h · gusts 21|Vatican City~69 km/h · gusts 71|Kingstown~69 km/h · gusts 11|Kuwait City~68 km/h · gusts 2|Port-aux-Français~68 km/h · gusts 52
            """
        let got = ExploreTheme.allCases.map { theme in
            theme.id + "|" + Explore.rank(theme, now).map { "\($0.place.name)~\($0.detail)" }.joined(separator: "|")
        }
        XCTAssertEqual(got.joined(separator: "\n"), expected)
    }

    func testParseNow() throws {
        let one = #"{"utc_offset_seconds": 3600, "current": {"time": 5, "temperature_2m": -3.5, "weather_code": 73, "is_day": 0, "rain": 0.5, "showers": 0.25, "cloud_cover_low": 40}, "daily": {"sunrise": [1], "sunset": [2]}}"#
        let single = try WeatherAPI.parseNow(Data(one.utf8))
        XCTAssertEqual(single.count, 1)
        XCTAssertEqual(single[0]?.now.data.rain, 0.75)
        XCTAssertEqual(single[0]?.now.data.lowCloud, 40)
        XCTAssertEqual(single[0]?.now.isDay, false)
        XCTAssertEqual(single[0]?.daylight.count, 1)
        XCTAssertEqual(try WeatherAPI.parseNow(Data("[\(one),{}]".utf8)).map { $0 == nil }, [false, true])
    }
}
