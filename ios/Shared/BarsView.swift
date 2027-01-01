import SwiftUI
import HuecastCore

/// The bars, the night line with its moons and suns, and the rain and snow
/// marks. Also drawn on the How it works page
struct BarsView: View {
    var skies: [HourSky]
    var selected: Int
    var fingerX: CGFloat?
    var ink: Ink
    var gap: CGFloat
    var padTop: CGFloat
    var padBottom: CGFloat
    var lineBottom: CGFloat
    var ticks = false

    struct Bar { var x: CGFloat; var width: CGFloat; var mag: CGFloat }

    /// Dock-style magnification: bars near the finger grow taller and
    /// wider, pushing their neighbours aside (~2.5 bars either side feel it)
    static func layout(count n: Int, width: CGFloat, gap: CGFloat, fingerX: CGFloat?) -> [Bar] {
        guard n > 0, width > 0 else { return [] }
        let bump = (0..<n).map { i -> CGFloat in
            guard let fingerX else { return 0 }
            let d = CGFloat(i) - (fingerX / width * CGFloat(n) - 0.5)
            return exp(-(d * d) / 12.5)
        }
        let unit = max(0, width - gap * CGFloat(n - 1)) / bump.reduce(0) { $0 + 1 + 1.4 * $1 }
        var x: CGFloat = 0
        return bump.map { g in
            let w = unit * (1 + 1.4 * g)
            defer { x += w + gap }
            return Bar(x: x, width: w, mag: 1 + 0.55 * g)
        }
    }

    var body: some View {
        GeometryReader { g in
            let width = g.size.width, height = g.size.height
            let n = skies.count
            let bars = Self.layout(count: n, width: width, gap: gap, fingerX: fingerX)
            let temps = skies.map(\.hour.temp)
            let lo = temps.min() ?? 0
            let range = max((temps.max() ?? 0) - lo, 4)
            let area = max(height - padTop - padBottom, 0)
            let bottom = height - padBottom

            ZStack(alignment: .topLeading) {
                night(slot: width / CGFloat(max(n, 1)), y: height - lineBottom)

                if bars.count == n {
                    ForEach(skies.indices, id: \.self) { i in
                        let s = skies[i], b = bars[i], on = i == selected
                        let h = max(4, area * CGFloat(0.18 + (s.hour.temp - lo) / range * 0.82)) * b.mag * (on ? 1.1 : 1)
                        bar(s, selected: on)
                            .frame(width: b.width, height: h)
                            .offset(x: b.x, y: bottom - h)
                            .zIndex(on ? 1 : 0)
                        WeatherMarks(levels: s.condition.levels, color: ink.soft)
                            .frame(width: b.width, height: 20, alignment: .bottom)
                            .offset(x: b.x, y: bottom - h - 24)
                        if ticks, i > 0, let hour = s.local.hour, hour % 6 == 0 {
                            Text(Format.pad(hour))
                                .font(Type.montserrat(8)).tracking(0.8)
                                .foregroundStyle(ink.soft)
                                .fixedSize()
                                .frame(width: b.width)
                                .offset(x: b.x, y: bottom + 11)
                        }
                    }
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
        }
    }

    /// Night hours: one straight line under the bars, a small moon where
    /// each night starts and a sun where it ends
    private func night(slot: CGFloat, y: CGFloat) -> some View {
        ForEach(skies.indices, id: \.self) { i in
            let isDay = skies[i].hour.isDay
            let before = i == 0 ? true : skies[i - 1].hour.isDay
            let x = CGFloat(i) * slot
            if !isDay {
                Rectangle().fill(ink.faint).frame(width: slot, height: 2).offset(x: x, y: y - 2)
            }
            if !isDay && before {
                Circle().strokeBorder(ink.soft, lineWidth: 1.2).frame(width: 7, height: 7).offset(x: x - 9, y: y - 4.5)
            }
            if isDay && !before {
                Circle().fill(ink.soft).frame(width: 7, height: 7).offset(x: x + 2, y: y - 4.5)
            }
        }
    }

    /// Each bar is that hour's sky: time colour at the bottom, temperature on top
    private func bar(_ s: HourSky, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        return shape
            .fill(LinearGradient(stops: oklchStops(s.timeColor, s.tempColor, count: 5), startPoint: .bottom, endPoint: .top))
            .overlay(shape.strokeBorder(.white.opacity(selected ? 0.4 : 0.22), lineWidth: 1))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous).strokeBorder(ink.main, lineWidth: 1.5).padding(-1.5)
                }
            }
    }
}

/// Precipitation: rain ticks or snow dots, more for heavier
struct WeatherMarks: View {
    var levels: Levels
    var color: Color
    var tick: CGFloat = 6

    var body: some View {
        if let mark = Conditions.marks(levels) {
            if mark.snow {
                VStack(spacing: 2) {
                    ForEach(0..<mark.count, id: \.self) { _ in Circle().fill(color).frame(width: 3, height: 3) }
                }
            } else {
                HStack(spacing: 2) {
                    ForEach(0..<mark.count, id: \.self) { _ in Rectangle().fill(color).frame(width: 1, height: tick) }
                }
            }
        }
    }
}
