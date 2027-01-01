import SwiftUI
import GameController
import HuecastCore

/// The whole screen: the sky, the circle, a few words, the timeline and
/// whatever is open on top
struct RootView: View {
    @Bindable var model: AppModel
    @State private var sunFrame = CGRect.zero

    var body: some View {
        GeometryReader { g in
            let m = Metrics(size: CGSize(width: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing,
                                         height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom),
                            safe: g.safeAreaInsets)
            screen(m)
                .frame(width: m.size.width, height: m.size.height)
                .ignoresSafeArea()
        }
        .ignoresSafeArea(.keyboard)
        .background(Color(Tokens.bg).ignoresSafeArea())
        .statusBarHidden(model.mode == .wallpaper)
        .persistentSystemOverlays(model.mode == .wallpaper ? .hidden : .automatic)
        .fullScreenCover(isPresented: $model.showHow) { HowView() }
    }

    private func screen(_ m: Metrics) -> some View {
        let cur = model.current
        let lum = cur?.luminance ?? 0
        let ink = Ink(dark: lum > 0.55)
        let overlay = model.showSearch || model.showExtremes || model.showDays

        return ZStack {
            SkyView(paint: cur.map { SkyPaint(time: $0.timeColor, temp: $0.tempColor) },
                    darken: cur?.condition.fx.darken ?? 0)
                .contentShape(Rectangle())
                .onTapGesture { setMode(model.mode == .full ? .clean : .full) }
                .onLongPressGesture(minimumDuration: 0.6, maximumDistance: 10) {
                    Haptic.hold()
                    setMode(model.mode == .wallpaper ? .full : .wallpaper)
                }
                .accessibilityElement()
                .accessibilityIdentifier("sky")
                .accessibilityLabel("Sky")
                .accessibilityHint("Tap to hide or show the buttons, hold for the wallpaper view")
                .accessibilityAddTraits(.isButton)

            SceneView(state: cur?.scene, anchor: sunFrame.minY...max(sunFrame.maxY, sunFrame.minY))
                // white over light skies turns dark, like the original drops
                .blendMode(ink.dark ? .exclusion : .normal)

            CentreView(model: model, m: m, ink: ink, wallpaper: model.mode == .wallpaper)

            if model.mode != .wallpaper {
                if model.mode == .full {
                    toolbar(m, ink: ink)
                        .transition(.opacity.combined(with: .offset(y: -12)))
                }

                if model.forecast != nil, !failed {
                    TimelineBar(model: model, m: m, ink: ink)
                        .opacity(model.isReady ? 1 : 0.3)
                        .allowsHitTesting(model.isReady)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity.combined(with: .offset(y: 16)))
                }
                if let log = model.demoLog {
                    Text(log.uppercased())
                        .font(Type.montserrat(8)).tracking(0.64)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(ink.soft)
                        .padding(.horizontal, m.gutter)
                        .padding(.bottom, 4)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .allowsHitTesting(false)
                }
            }

            Group {
                if model.showMenu, model.mode == .full { MenuPanel(model: model, m: m, picture: pictureOf(m, ink)) }
                if model.showSearch { SearchView(model: model, m: m).transition(.opacity) }
                if model.showExtremes { ExtremesSheet(model: model, m: m) }
                if model.showDays { DaysSheet(model: model, m: m) }
                if let toast = model.toast, model.mode != .wallpaper { toastView(toast, m) }
            }
            .environment(\.colorScheme, .dark)

            Shortcuts(model: model, setMode: setMode, picture: pictureOf(m, ink))
        }
        .coordinateSpace(name: "app")
        .onPreferenceChange(SunFrameKey.self) { frame in
            MainActor.assumeIsolated { sunFrame = frame }
        }
        .foregroundStyle(ink.main)
        .animation(.easeOut(duration: 0.25), value: model.showSearch)
        .animation(ease(0.32), value: model.showExtremes)
        .animation(ease(0.32), value: model.showDays)
        .animation(ease(0.22), value: model.showMenu)
        .animation(ease(0.5), value: model.toast)
        .animation(.easeOut(duration: 0.3), value: model.status)
        .animation(.easeInOut(duration: 1.2), value: ink.dark)
        // the status bar follows the text: dark on very pale skies
        .preferredColorScheme(ink.dark && !overlay ? .light : .dark)
    }

    private var failed: Bool { if case .failed = model.status { return true } else { return false } }

    private func setMode(_ mode: ViewMode) {
        withAnimation(ease(0.45)) { model.mode = mode }
    }

    private func pictureOf(_ m: Metrics, _ ink: Ink) -> @MainActor () -> Picture? {
        { [model, sunFrame] in Picture(model: model, m: m, ink: ink, sunFrame: sunFrame) }
    }

    // MARK: - Toolbar

    private func toolbar(_ m: Metrics, ink: Ink) -> some View {
        HStack(spacing: 10) {
            Button { model.openSearch() } label: { ToolLabel(icon: "search") }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Search city")
                .accessibilityIdentifier("search")
            Spacer()
            DiceButton(model: model)
            Button { model.showMenu.toggle() } label: { ToolLabel(icon: "cog") }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Options")
                .accessibilityIdentifier("menu")
        }
        .padding(.top, m.topEdge)
        .padding(.horizontal, m.gutter)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func toastView(_ text: String, _ m: Metrics) -> some View {
        Text(text.uppercased())
            .font(Type.montserrat(10, .semibold)).tracking(1.5)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Glass.toast, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, max(70, m.topEdge + 56))
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .accessibilityIdentifier("toast")
            .transition(.opacity.combined(with: .offset(y: -12)))
    }
}

struct SunFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

/// A whisper of glass: the sky lightly blurred behind a faint pane with a
/// hairline rim, just enough to hold the icon
struct ToolLabel: View {
    var icon: String

    var body: some View {
        Icon(name: icon, size: 20)
            .opacity(0.75)
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial.opacity(0.3), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
            .contentShape(Circle())
    }
}

/// A tap opens somewhere extreme right now; holding it opens the sheet to
/// choose which
private struct DiceButton: View {
    var model: AppModel
    @State private var pressed = false

    var body: some View {
        ToolLabel(icon: "dice")
            .scaleEffect(pressed ? 0.92 : 1)
            .animation(ease(0.25), value: pressed)
            .onTapGesture { model.rollDice() }
            .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30) {
                Haptic.hold()
                model.openExtremes()
            } onPressingChanged: { pressed = $0 }
            .accessibilityElement()
            .accessibilityLabel("Random extreme weather")
            .accessibilityHint("Hold to choose")
            .accessibilityIdentifier("dice")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.rollDice() }
            .accessibilityAction(named: "Choose the extreme") { model.openExtremes() }
    }
}

// MARK: - Condition, circle, temperature, place

struct CentreView: View {
    var model: AppModel
    var m: Metrics
    var ink: Ink
    var wallpaper = false

    var body: some View {
        let cur = model.current
        VStack(spacing: 0) {
            headline(cur)
                .shadow(color: shade, radius: 7, y: 1)
                .padding(.bottom, m.conditionGap)
                .hide(wallpaper)

            circle(cur)
                .background(GeometryReader { g in
                    Color.clear.preference(key: SunFrameKey.self, value: g.frame(in: .named("app")))
                })
                .allowsHitTesting(false)

            Group {
                if case .failed = model.status { retry } else { temperature(cur) }
            }
            .shadow(color: shade, radius: 7, y: 1)
            .padding(.top, m.tempGap)
            .hide(wallpaper)

            words(cur)
                .shadow(color: shade, radius: 7, y: 1)
                .padding(.top, 10)
                .hide(wallpaper)
        }
        .padding(.top, m.contentTop)
        .padding(.bottom, m.contentBottom)
        .padding(.horizontal, m.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// a soft shadow keeps white words readable over mid-bright skies; never
    /// on the circle, whose see-through glow it would turn grey
    private var shade: Color {
        let lum = model.current?.luminance ?? 0
        return .black.opacity(lum > 0.3 && lum <= 0.55 ? 0.18 : 0)
    }

    private var isBusy: Bool { model.status == .locating || model.status == .loading }

    private func headline(_ cur: HourSky?) -> some View {
        let text: String
        switch model.status {
        case .locating: text = "locating"
        case .loading: text = "loading"
        case let .failed(message, _): text = message
        case .ready: text = cur?.condition.label ?? ""
        }
        return StatusPulse(active: isBusy) {
            Text(text.uppercased())
                .font(Type.montserrat(m.conditionSize, isBusy ? .semibold : .bold))
                .tracking(m.conditionSize * 0.25)
                .multilineTextAlignment(.center)
                .foregroundStyle(isBusy ? ink.soft : ink.main)
        }
        .frame(maxWidth: Type.ch(m.conditionSize, .bold) * 22)
        .frame(minHeight: m.conditionSize * 1.2)
        .id(text)
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -16)), removal: .identity))
        .animation(ease(0.9), value: text)
        .allowsHitTesting(false)
        .accessibilityIdentifier("condition")
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func circle(_ cur: HourSky?) -> some View {
        switch model.status {
        case .locating, .loading:
            LoaderView(size: m.icon)
        case .failed:
            Circle().strokeBorder(ink.soft, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .frame(width: m.icon, height: m.icon)
        case .ready:
            if let cur {
                SunView(state: cur.sun(edge: ink.dark), size: m.icon, ring: 6)
                    .foregroundStyle(.white)
            }
        }
    }

    private func temperature(_ cur: HourSky?) -> some View {
        let em = m.tempSize
        let value = cur.map { model.toUnit($0.hour.temp) } ?? 0
        return Button { model.toggleUnit() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(value)")
                    .font(Type.montserrat(em, .light).monospacedDigit())
                    .tracking(-0.02 * em)
                    .roll(value, model.rollDirection)
                Text("°")
                    .font(Type.montserrat(em * 0.5, .light))
                    .alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + em * 0.35 }
                Text(model.unit.rawValue)
                    .font(Type.montserrat(em * 0.24, .semibold)).tracking(em * 0.036)
                    .foregroundStyle(ink.soft)
                    .alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + em * 0.456 }
            }
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: em + 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 1))
        .opacity(model.isReady ? 1 : 0)
        .allowsHitTesting(model.isReady && !wallpaper)
        .accessibilityLabel("\(value) degrees \(model.unit == .f ? "Fahrenheit" : "Celsius")")
        .accessibilityHint("Switches between Celsius and Fahrenheit")
        .accessibilityIdentifier("temperature")
        .accessibilityHidden(!model.isReady || wallpaper)
    }

    private var retry: some View {
        Button { model.retry() } label: {
            Text("RETRY")
                .font(Type.montserrat(10, .semibold)).tracking(2.5)
                .padding(.horizontal, 22).padding(.vertical, 11)
                .overlay(Capsule().strokeBorder(ink.faint))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.97))
    }

    private func words(_ cur: HourSky?) -> some View {
        VStack(spacing: 6) {
            Text((model.place?.label ?? " ").uppercased())
                .accessibilityIdentifier("city")
            if case let .failed(_, detail) = model.status {
                Text(detail)
                    .font(Type.montserrat(10)).tracking(0.4)
                    .foregroundStyle(ink.soft)
                    .textSelection(.enabled)
                    .frame(maxWidth: 260)
                    .padding(.top, 8)
            } else {
                let date = model.isReady ? cur.map { Format.date($0.local) } ?? " " : " "
                Text(date.uppercased())
                    .foregroundStyle(ink.soft)
                    .roll(date, model.rollDirection)
                    .accessibilityIdentifier("date")
            }
        }
        .font(Type.montserrat(12)).tracking(2.04)
        .multilineTextAlignment(.center)
        .padding(.bottom, 6)
        .frame(minHeight: m.short ? 0 : 36, alignment: .top)
        .allowsHitTesting(!model.isReady)
    }
}

extension View {
    /// CSS visibility: hidden: keeps its space
    func hide(_ on: Bool) -> some View { opacity(on ? 0 : 1).allowsHitTesting(!on).accessibilityHidden(on) }

    /// Odometer-style number change: forward in time the new value comes up
    /// from below, back in time it comes down from above
    func roll<V: Equatable>(_ value: V, _ direction: Int) -> some View {
        contentTransition(direction == 0 ? .identity : .numericText(countsDown: direction < 0))
            .animation(direction == 0 ? nil : ease(0.32), value: value)
    }
}

/// "Locating" and "Loading" breathe
private struct StatusPulse<Content: View>: View {
    var active: Bool
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if active && !reduceMotion {
            TimelineView(.animation) { t in
                content.opacity(0.725 - 0.275 * cos(t.date.timeIntervalSinceReferenceDate * .pi / 1.4))
            }
        } else {
            content
        }
    }
}

/// The app icon at the size of the sun, its sun breathing
struct LoaderView: View {
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { t in
            let now = reduceMotion ? 0 : t.date.timeIntervalSinceReferenceDate
            IconArt(size: size, sunScale: 0.98 - 0.06 * cos(now * 2 * .pi / 2.4))
        }
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .accessibilityHidden(true)
    }
}

/// The app icon's artwork (icons/icon.svg): its sun, cut by the two glass
/// cloud bands that run under it, on the glowing sky
struct IconArt: View {
    var size: CGFloat
    var sunScale: Double = 1

    private func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

    private func glow(_ stops: [Gradient.Stop], _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> some View {
        RadialGradient(stops: stops, center: UnitPoint(x: x, y: y), startRadius: 0, endRadius: size * radius)
    }

    /// A cloud band: frosted glass running under the sun
    private func band(top: CGFloat, height: CGFloat) -> some View {
        LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.2), .white.opacity(0.42)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: size, height: size * height)
            .offset(y: size * (top + height / 2 - 0.5))
    }

    var body: some View {
        let d = size * 0.594
        ZStack {
            LinearGradient(colors: [rgb(255, 203, 82), rgb(251, 148, 64), Color(Tokens.tempVeryHot)],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
            glow([.init(color: rgb(214, 42, 85), location: 0),
                  .init(color: rgb(224, 56, 79, 0.7), location: 0.45),
                  .init(color: rgb(238, 106, 74, 0), location: 1)], 0.42, 0.86, 0.58)
            glow([.init(color: rgb(255, 201, 168, 0.9), location: 0),
                  .init(color: rgb(255, 176, 143, 0), location: 1)], 1, 1, 0.5)
            glow([.init(color: rgb(255, 240, 191, 0.95), location: 0),
                  .init(color: rgb(255, 217, 120, 0), location: 1)], 0.96, 0.02, 0.75)
            band(top: 0.523, height: 0.031)
            band(top: 0.633, height: 0.051)
            Circle()
                .fill(RadialGradient(colors: [.white, rgb(255, 252, 249), rgb(255, 211, 198)],
                                     center: UnitPoint(x: 0.57, y: 0.3), startRadius: 0, endRadius: d * 0.76))
                .frame(width: d, height: d)
                .mask {
                    VStack(spacing: 0) {
                        Rectangle().frame(height: d * 0.54)
                        Color.clear.frame(height: d * 0.052)
                        Rectangle().frame(height: d * 0.132)
                        Color.clear.frame(height: d * 0.085)
                        Rectangle()
                    }
                }
                .scaleEffect(sunScale)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

// MARK: - Hardware keyboard: the web app's single keys

private struct Shortcuts: View {
    var model: AppModel
    var setMode: (ViewMode) -> Void
    var picture: @MainActor () -> Picture?

    var body: some View {
        Group {
            if model.anyOverlay {
                key("Close", .escape) {
                    model.showSearch = false; model.showMenu = false
                    model.showExtremes = false; model.showDays = false
                }
            } else {
                Group {
                    key("Search city", "/") { model.openSearch() }
                    key("Search city", "k", .command) { model.openSearch() }
                    key("Random extreme weather", "r") { model.rollDice() }
                    key("Choose the extreme", "r", .shift) { model.openExtremes() }
                    key("Use my location", "l") { model.locate() }
                    key("Next days", "n") { model.openDays() }
                    key("Wallpaper", "w") { setMode(model.mode == .wallpaper ? .full : .wallpaper) }
                    key("Clean view", "h") { setMode(model.mode == .full ? .clean : .full) }
                }
                Group {
                    key("Pin this place", "p") { model.togglePinHere() }
                    key("Save as scene", "s") { model.saveScene() }
                    key("Save as picture", "d") { picture()?.save(model) }
                    key("Share", "e") { picture()?.share(model) }
                    key("Units", "u") { model.toggleUnit() }
                    key("How it works", "/", .shift) { model.showHow = true }
                }
                Group {
                    key("Next hour", .rightArrow) { model.select(model.selected + 1) }
                    key("Previous hour", .leftArrow) { model.select(model.selected - 1) }
                    key("First hour", .home) { model.select(0) }
                    key("Last hour", .end) { model.select(model.skies.count - 1) }
                }
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func key(_ title: String, _ k: KeyEquivalent, _ mods: EventModifiers = [], action: @escaping () -> Void) -> some View {
        Button(title, action: action).keyboardShortcut(k, modifiers: mods)
    }
}

/// The menu shows the keys only when there is a keyboard
var hasKeyboard: Bool { GCKeyboard.coalesced != nil }
