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
