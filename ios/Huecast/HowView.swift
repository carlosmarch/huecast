import SwiftUI
import HuecastCore

/// "How it works". Every demo is drawn with the app's own code (palette,
/// conditions, scene), so it always matches the app
struct HowView: View {
    @Environment(\.dismiss) private var dismiss

    static let page = Color(RGB(hex: "#0e0e0f"))
    static let panel = Color(RGB(hex: "#141416"))
    static let line = Color.white.opacity(0.08)
    static let lineStrong = Color.white.opacity(0.14)
    static let text = Color(RGB(hex: "#f4f4f5"))
    static let soft = Color(RGB(hex: "#a1a1a8"))
    static let faint = Color(RGB(hex: "#6b6b73"))

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("How to read").frame(height: 39.5)
                    Text("the sky").frame(height: 39.5)
                }
                .font(Type.inter(38, .semibold)).tracking(-1.3)
                .foregroundStyle(Self.text)
                .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                (Text("Everything on screen is drawn from the forecast for that place and hour. No photos, no icons. ")
                    + Text("[New\u{a0}here?\u{a0}Start\u{a0}with\u{a0}the\u{a0}overview\u{a0}›](https://huecast.app/product/)"))
                    .font(Type.inter(17)).lineSpacing(6)
                    .foregroundStyle(Self.soft).tint(Self.text)
                    .padding(.top, 20)

                skyAndCircle
                weather
                timeline
                buttons
                tips
                privacy
                footer
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 56)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity)
        }
        .background(Self.page.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { nav }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    private var nav: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Icon(name: "back").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .padding(.leading, -10)
            .accessibilityLabel("Back to Huecast")
            .accessibilityIdentifier("back")
            .keyboardShortcut(.cancelAction)
            Text("How it works").font(Type.inter(15, .semibold)).foregroundStyle(Self.text)
            Spacer()
            Link("About Huecast", destination: URL(string: "https://huecast.app/product/")!)
                .font(Type.inter(13)).tint(Self.soft)
        }
        .foregroundStyle(Self.text)
        .frame(maxWidth: 760)
        .frame(height: 60)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background {
            ZStack { Rectangle().fill(.ultraThinMaterial); Self.page.opacity(0.6) }.ignoresSafeArea()
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Self.line).frame(height: 1) }
    }

    // MARK: - Pieces

    private func section<C: View>(_ n: String, _ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Self.line).frame(height: 1).padding(.bottom, 28)
            Text(n).font(Type.inter(12)).foregroundStyle(Self.faint).padding(.bottom, 8)
            Text(title).font(Type.inter(24, .semibold)).tracking(-0.6).foregroundStyle(Self.text).padding(.bottom, 14)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.top, 72)
    }

    /// **bold** words are brighter, like the web page's
    private func para(_ markdown: String) -> some View {
        var s = (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
        for run in s.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            s[run.range].inlinePresentationIntent = nil
            s[run.range].font = Type.inter(15, .medium)
            s[run.range].foregroundColor = Self.text
        }
        return Text(s).font(Type.inter(15)).lineSpacing(6).foregroundStyle(Self.soft).tint(Self.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 16)
    }

    private func sub(_ title: String, _ unit: String = "") -> some View {
        HStack(spacing: 8) {
            Text(title).font(Type.inter(14, .medium)).foregroundStyle(Self.text)
            Text(unit).font(Type.inter(14)).foregroundStyle(Self.faint)
        }
        .padding(.top, 28)
    }

    private func tiles<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8, content: content)
            .padding(.top, 12).padding(.bottom, 8)
    }

    private func strip(_ title: String, _ colors: [RGB], _ ticks: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).foregroundStyle(Self.soft)
            LinearGradient(colors: colors.map { Color($0) }, startPoint: .leading, endPoint: .trailing)
                .frame(height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Self.lineStrong, lineWidth: 1))
                .padding(.top, 8).padding(.bottom, 6)
            HStack(spacing: 0) {
                ForEach(ticks.indices, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    Text(ticks[i])
                }
            }
            .foregroundStyle(Self.faint)
        }
        .font(Type.inter(12).monospacedDigit())
        .padding(.top, 2).padding(.bottom, 20)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 01

    private var skyAndCircle: some View {
        section("01", "Sky & circle") {
            para("The background mixes a colour for the **time of day** (following the real sunrise and sunset) with one for the **temperature**. Clouds, fog and rain drain the colour; snow brightens it.")
            strip("Time of day", (0...24).map { Palette.color(hour: Double($0)) }, ["00", "06", "12", "18", "24"])
            strip("Temperature", (0...24).map { Palette.color(celsius: -20 + Double($0) * 2.5) },
                  ["−20°", "−10°", "0°", "10°", "20°", "30°", "40°"])
            para("The circle is the sun by day and a ring (the moon) at night. The hotter it is, the more it pulses. Thick cloud veils it, and below −5° an ice halo appears.")
            tiles {
                ForEach(Sky.sunSteps.reversed(), id: \.step.name) { s in
                    let mild = s.min == -.infinity
                    let name = s.step.name.lowercased(), p = s.step.pulses
                    SkyTile(hour: 13, temp: mild ? 12 : s.min + 2, title: mild ? "Under 15°" : "\(Int(s.min))° +",
                            sub: p > 0 ? "\(name) · \(p) pulse\(p > 1 ? "s" : "")" : name)
                }
                SkyTile(hour: 12, temp: 16, code: 3, title: "Clouds", sub: "veiled sun")
                SkyTile(hour: 23, temp: 14, title: "Night", sub: "moon, stars", live: true)
                SkyTile(hour: 23, temp: -15, title: "Below −5°", sub: "ice halo", live: true)
            }
        }
    }

    // MARK: - 02

    private static let rainAt = [0.3, 1.5, 5, 12, 35, 70]
    private static let snowAt = [0.1, 0.6, 1.8, 3.5, 7]

    /// "0.5–2.5" style ranges from the step limits
    private func range(_ steps: [Conditions.Step], _ i: Int) -> String {
        let fmt = { (v: Double) in v >= 10 || v == v.rounded() ? "\(Int(v.rounded()))" : "\(v)" }
        if steps[i].max == .infinity { return "\(fmt(steps[i - 1].max))+" }
        return i == 0 ? "< \(fmt(steps[i].max))" : "\(fmt(steps[i - 1].max))–\(fmt(steps[i].max))"
    }

    private var weather: some View {
        section("02", "Weather") {
            para("Drawn live, in steps set by the measured amount. Rain and snow steps also get marks in the timeline (top right of each tile).")
            sub("Rain", "mm per hour")
            tiles {
                ForEach(Conditions.rainSteps.indices, id: \.self) { i in
                    SkyTile(hour: 15, temp: 14, code: 63, data: HourData(rain: Self.rainAt[i], snow: 0, vis: 20000),
                            title: Conditions.rainSteps[i].name, sub: range(Conditions.rainSteps, i), live: true, marks: true)
                }
            }
            sub("Snow", "cm per hour")
            tiles {
                ForEach(Conditions.snowSteps.indices, id: \.self) { i in
                    SkyTile(hour: 11, temp: -2, code: 73, data: HourData(rain: 0, snow: Self.snowAt[i], vis: 20000),
                            title: Conditions.snowSteps[i].name, sub: range(Conditions.snowSteps, i), live: true, marks: true)
                }
            }
            sub("And the rest")
            tiles {
                SkyTile(hour: 13, temp: 20, code: 2, data: HourData(cloud: 50, lowCloud: 50), title: "Clouds", sub: "bands, by cover", live: true)
                SkyTile(hour: 12, temp: 12, code: 3, data: HourData(cloud: 100, lowCloud: 100), title: "Overcast", sub: "veiled sun", live: true)
                SkyTile(hour: 8, temp: 9, code: 45, data: HourData(rain: 0, snow: 0, vis: 300), title: Conditions.fogSteps[1].name,
                        sub: "300 m visibility", live: true)
                SkyTile(hour: 18, temp: 24, code: 95, data: HourData(rain: 5, vis: 20000), title: "Storm", sub: "lightning", live: true)
                SkyTile(hour: 14, temp: 18, code: 2, wind: 62, data: HourData(rain: 0, snow: 0, vis: 20000), title: "Wind",
                        sub: "streaks from \(Int(Conditions.calmWind)) km/h", live: true)
            }
        }
    }

    // MARK: - 03

    private var timeline: some View {
        section("03", "Timeline") {
            para("The next 24 hours. Drag across the bars and the whole screen moves to that hour. Hold the bars for the next 7 days, each as a small timeline; pick one to put its 24 hours on the timeline.")
            SampleTimeline()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], spacing: 0) {
                legend("Colour", "that hour's sky") {
                    Circle().fill(LinearGradient(colors: [Color(Tokens.timeDusk), Color(Tokens.tempVeryHot)], startPoint: .bottom, endPoint: .top))
                }
                legend("Height", "the temperature") {
                    HStack(spacing: 5) {
                        ForEach(0..<2, id: \.self) { _ in Rectangle().fill(.white.opacity(0.7)).frame(width: 4, height: 19) }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom).clipShape(Circle())
                }
                legend("Ticks", "rain, more when heavier") { WeatherMarks(levels: Self.levels(rain: 3), color: Self.text, tick: 7) }
                legend("Dots", "snow, more when heavier") { WeatherMarks(levels: Self.levels(snow: 3), color: Self.text) }
                legend("Line", "the night, sunset to sunrise") {
                    HStack(spacing: 0) {
                        Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.2).frame(width: 7, height: 7)
                        Rectangle().fill(.white.opacity(0.7)).frame(width: 8, height: 2)
                        Circle().fill(.white.opacity(0.7)).frame(width: 7, height: 7)
                    }
                }
            }
        }
    }

    private static func levels(rain: Int = 0, snow: Int = 0) -> Levels {
        Conditions.condition(code: 63, data: HourData(rain: rain > 0 ? 5 : 0, snow: snow > 0 ? 1.8 : 0, vis: 20000)).levels
    }

    private func legend<I: View>(_ title: String, _ text: String, @ViewBuilder icon: () -> I) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Self.panel)
                icon()
                Circle().strokeBorder(Self.lineStrong, lineWidth: 1)
            }
            .frame(width: 32, height: 32)
            .foregroundStyle(Self.text)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Type.inter(14, .medium)).foregroundStyle(Self.text)
                Text(text).font(Type.inter(14)).foregroundStyle(Self.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { Rectangle().fill(Self.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 04, 05, 06

    private var buttons: some View {
        section("04", "Buttons") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], spacing: 0) {
                legend("Search", "any city; pinned places come first") { Icon(name: "search") }
                legend("Random", "somewhere extreme right now; hold to choose which") { Icon(name: "dice") }
                legend("My location", "the weather where you are") { Icon(name: "locate") }
                legend("Pin", "keep the place at the top of search") { Icon(name: "pin") }
                legend("Save scene", "this place, hour and forecast, to reopen") { Icon(name: "scene") }
                legend("Save picture", "the screen as an image, in Photos") { Icon(name: "save") }
                legend("Share", "a link, with the picture") { Icon(name: "share") }
                legend("Units", "tap the temperature for °C / °F") { Text("°").font(Type.inter(15, .semibold)) }
            }
        }
    }

    private var tips: some View {
        section("05", "Tips") {
            VStack(alignment: .leading, spacing: 0) {
                tip("Hold the sky for wallpaper view: only the sky and the sun or moon. Tap it to hide the buttons.", first: true)
                tip("Hold the timeline for the next 7 days. Hold it again and pick Next 24 hours to come back to now.")
                tip("It works offline with the last forecast.")
                if hasKeyboard {
                    tip("/ search · R random · ⇧R choose the extreme · ← → hours · N next days · H clean view · ? this page")
                }
            }
        }
    }

    private func tip(_ text: String, first: Bool = false) -> some View {
        Text(text)
            .font(Type.inter(14)).lineSpacing(4)
            .foregroundStyle(Self.soft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, first ? 0 : 11).padding(.bottom, 11)
            .overlay(alignment: .top) { if !first { Rectangle().fill(Self.line).frame(height: 1) } }
    }

    private var privacy: some View {
        section("06", "Privacy") {
            para("Forecasts come from [Open‑Meteo](https://open-meteo.com), city names from BigDataCloud and Open‑Meteo. Your location only goes to them. No server, no account: pins, units and your last place stay on this device."
                + (Analytics.enabled ? " Anonymous usage statistics (Google Analytics) record which features are used, never your location or the places you look at." : ""))
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 28) {
            Rectangle().fill(Self.line).frame(height: 1).padding(.bottom, 12)
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text("Open Huecast").foregroundStyle(Self.page)
                        .padding(.horizontal, 18).frame(height: 40)
                        .background(Self.text, in: Capsule())
                }
                Link(destination: URL(string: "https://huecast.app/product/")!) {
                    Text("About Huecast").foregroundStyle(Self.text)
                        .padding(.horizontal, 18).frame(height: 40)
                        .overlay(Capsule().strokeBorder(Self.lineStrong, lineWidth: 1))
                }
            }
            .font(Type.inter(14, .medium))
            .buttonStyle(PressStyle(scale: 0.97))
            Text("Huecast · made in 2016 as Timecast, rebuilt in 2026 · Carlos March")
                .font(Type.inter(12)).foregroundStyle(Self.faint)
        }
        .padding(.top, 72)
    }
}

// MARK: - A small sky

private func sample(hour: Double, temp: Double, code: Int, wind: Double = 10, data: HourData = HourData()) -> HourSky {
    // clock time = sky time: no real sunrise or sunset here
    HourSky(Hour(time: hour * 3600, temp: temp, feels: nil, code: code, isDay: Sky.isDayHour(hour), wind: wind, data: data),
            offset: 0, daylight: [], clock: Date())
}

/// live = with weather particles
private struct SkyTile: View {
    var hour: Double
    var temp: Double
    var code = 0
    var wind = 10.0
    var data = HourData()
    var title: String
    var sub: String
    var live = false
    var marks = false

    var body: some View {
        let s = sample(hour: hour, temp: temp, code: code, wind: wind, data: data)
        let ink = s.luminance > 0.55 ? Color(Tokens.inkDark) : .white
        GeometryReader { g in
            let orb = g.size.width * 0.34
            ZStack {
                CSSGradient(from: s.timeColor, to: s.tempColor)
                Color(Tokens.veil).opacity(s.condition.fx.darken)
                SunView(state: s.sun(edge: false), size: orb, ring: 3)
                    .foregroundStyle(.white)
                    .position(x: g.size.width / 2, y: g.size.height * 0.4)
                if live {
                    SceneView(state: lighter(s.scene), anchor: g.size.height * 0.28...g.size.height * 0.52)
                }
                VStack(spacing: 2) {
                    Text(title).font(Type.inter(11, .semibold))
                    Text(sub).font(Type.inter(9)).opacity(0.8)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(ink)
                .padding(.horizontal, 6).padding(.bottom, 9)
                .frame(maxHeight: .infinity, alignment: .bottom)
                if marks {
                    WeatherMarks(levels: s.condition.levels, color: ink, tick: 7)
                        .opacity(0.85).padding(9)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(HowView.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(sub)")
    }

    /// lighter than full screen, same proportions between steps
    private func lighter(_ s: SceneState) -> SceneState {
        var s = s
        let half = { (n: Int) in (n + 1) / 2 }
        s.fx.rain = half(s.fx.rain); s.fx.snow = half(s.fx.snow)
        s.fx.wind = half(s.fx.wind); s.fx.clouds = half(s.fx.clouds)
        return s
    }
}

// MARK: - A sample day you can scrub

private struct SampleTimeline: View {
    /// hour, WMO code, °C
    private static let day: [(Double, Int, Double)] = [
        (13, 0, 31), (14, 0, 31), (15, 1, 30), (16, 2, 28), (17, 3, 26), (18, 61, 23), (19, 63, 21), (20, 95, 20),
        (21, 63, 19), (22, 3, 18), (23, 0, 17), (0, 0, 16), (1, 0, 16), (2, 0, 15), (3, 0, 15), (4, 0, 15),
        (5, 0, 15), (6, 45, 16), (7, 45, 17), (8, 1, 20), (9, 0, 23), (10, 0, 25), (11, 0, 27), (12, 0, 29),
    ]
    private static let skies = day.map { sample(hour: $0.0, temp: $0.2, code: $0.1) }

    @State private var selected = 0
    @State private var direction = 0
    /// which way this drag set off
    @GestureState private var sideways: Bool?

    var body: some View {
        let s = Self.skies[selected]
        let label = "\(selected == 0 ? "Now" : "\(Format.pad(s.local.hour)):00") · \(Int(s.hour.temp))° · \(s.condition.label)"
        VStack(spacing: 8) {
            Text(label)
                .font(Type.inter(13, .semibold).monospacedDigit())
                .foregroundStyle(HowView.text)
                .roll(label, direction)
            GeometryReader { g in
                BarsView(skies: Self.skies, selected: selected, ink: Ink(dark: false),
                         gap: 3, padTop: 14, padBottom: 12, lineBottom: 5)
                    .contentShape(Rectangle())
                    // sideways only, so the page still scrolls over it
                    .simultaneousGesture(DragGesture(minimumDistance: 6)
                        .updating($sideways) { v, s, _ in
                            if s == nil { s = abs(v.translation.width) > abs(v.translation.height) }
                        }
                        .onChanged { v in
                            if sideways ?? (abs(v.translation.width) > abs(v.translation.height)) {
                                select(v.location.x / g.size.width)
                            }
                        })
                    .onTapGesture { select($0.x / g.size.width) }
            }
            .frame(height: 82)
            .animation(ease(0.2), value: selected)
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 18)
        .background(HowView.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(HowView.line, lineWidth: 1))
        .padding(.top, 4).padding(.bottom, 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sample timeline")
        .accessibilityValue(label)
        .accessibilityAdjustableAction { d in move(to: selected + (d == .increment ? 1 : -1)) }
    }

    private func select(_ fraction: CGFloat) { move(to: Int(fraction * CGFloat(Self.skies.count))) }

    private func move(to i: Int) {
        let i = min(max(i, 0), Self.skies.count - 1)
        guard i != selected else { return }
        direction = i > selected ? 1 : -1
        selected = i
        Haptic.tick()
    }
}
