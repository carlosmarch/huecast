import SwiftUI
import HuecastCore

// MARK: - Options menu

struct MenuPanel: View {
    var model: AppModel
    var m: Metrics
    var picture: @MainActor () -> Picture?
    @Environment(\.openURL) private var openURL

    private let rowHeight: CGFloat = 46
    /// 9 items, 2 dividers and the units row; scrolls only when the screen
    /// is too short for it (landscape phones)
    private var contentHeight: CGFloat { rowHeight * 9 + 9 * 2 + 4 + rowHeight + 12 }
    private var top: CGFloat { m.topEdge + 50 }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.clear.contentShape(Rectangle())
                .onTapGesture { model.showMenu = false }
                .accessibilityLabel("Close options")
                .accessibilityAddTraits(.isButton)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) { items }.padding(6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: min(260, m.size.width - 2 * m.gutter),
                   height: min(contentHeight, m.size.height - top - max(m.safe.bottom, 12)))
            .glassPane(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Glass.stroke, lineWidth: 1))
            .foregroundStyle(.white)
            .padding(.top, top)
            .padding(.trailing, m.gutter)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)).combined(with: .offset(y: -6)))
        .accessibilityAction(.escape) { model.showMenu = false }
    }

    @ViewBuilder
    private var items: some View {
        let pin = model.currentPin
        let pinned = pin.map(model.isPinned) ?? false
        let ready = model.isReady

        item("locate", "Use my location", key: "L") { model.locate() }
        item("days", "Next days", key: "N", enabled: model.hasDays) { model.openDays() }
        item("wallpaper", "Wallpaper", key: "W") { withAnimation(ease(0.45)) { model.mode = .wallpaper } }
        divider
        item(pinned ? "pin-fill" : "pin", pin.map { "\(pinned ? "Unpin" : "Pin") \($0.name)" } ?? "Pin this place",
             key: "P", id: "pin", enabled: pin != nil, closes: false) { model.togglePinHere() }
        item("scene", "Save as scene", key: "S", enabled: ready) { model.saveScene() }
        item("save", "Save as picture", key: "D", enabled: ready) { picture()?.save(model) }
        divider
        item("share", "Share", key: "E", enabled: ready) { picture()?.share(model) }
        item("how", "How it works", key: "?") {
            Analytics.track("open_how")
            model.showHow = true
        }
        item("site", "About Huecast", key: nil) { openURL(URL(string: "https://huecast.app/product/")!) }

        HStack {
            Text("Units")
            if hasKeyboard { keyCap("U") }
            Spacer()
            HStack(spacing: 0) { unit(.c); unit(.f) }
                .padding(3)
                .background(Glass.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .font(Type.inter(14, .medium))
        .padding(.horizontal, 14)
        .frame(height: rowHeight)
        .overlay(alignment: .top) { Rectangle().fill(Glass.row).frame(height: 1) }
        .padding(.top, 4)
    }

    private var divider: some View {
        Rectangle().fill(Glass.row).frame(height: 1).padding(.horizontal, 14).padding(.vertical, 4)
    }

    private func item(_ icon: String, _ title: String, key: String?, id: String? = nil, enabled: Bool = true,
                      closes: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            if closes { model.showMenu = false }
            action()
        } label: {
            HStack(spacing: 12) {
                Icon(name: icon).opacity(0.85)
                Text(title).font(Type.inter(14, .medium)).lineLimit(1)
                Spacer(minLength: 0)
                if let key, hasKeyboard { keyCap(key) }
            }
            .padding(.horizontal, 14)
            .frame(height: rowHeight)
        }
        .buttonStyle(RowStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityIdentifier("menu-\(id ?? icon)")
    }

    private func keyCap(_ key: String) -> some View {
        Text(key)
            .font(Type.inter(11, .semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .frame(minWidth: 20)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Glass.stroke, lineWidth: 1))
            .opacity(0.55)
            .accessibilityHidden(true)
    }

    private func unit(_ u: TempUnit) -> some View {
        let on = model.unit == u
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { model.unit = u } label: {
            Text("°\(u.rawValue)")
                .font(Type.inter(12, .semibold)).tracking(0.6)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(minWidth: 40)
                .background(on ? Glass.hover : .clear, in: shape)
                .overlay(shape.strokeBorder(on ? Glass.strokeStrong : .clear, lineWidth: 1))
                .opacity(on ? 1 : 0.6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(u == .c ? "Celsius" : "Fahrenheit")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Bottom sheets

/// A glass panel at the bottom; tap outside or pull it down to close
struct BottomSheet<Content: View>: View {
    var title: String
    var m: Metrics
    var close: () -> Void
    @ViewBuilder var content: Content
    @State private var pull: CGFloat = 0

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
        ZStack(alignment: .bottom) {
            Glass.backdrop
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)
                .transition(.opacity)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Capsule().fill(Glass.strokeStrong).frame(width: 36, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 14)
                    Text(title.uppercased())
                        .font(Type.inter(11, .semibold)).tracking(1.87)
                        .foregroundStyle(Glass.soft)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 12)
                        .accessibilityAddTraits(.isHeader)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(coordinateSpace: .global)
                        .onChanged { pull = max(0, $0.translation.height) }
                        .onEnded { v in
                            if v.predictedEndTranslation.height > 120 { close() } else { withAnimation(ease(0.3)) { pull = 0 } }
                        }
                )
                content
            }
            .padding(.top, 8)
            .padding(.horizontal, 16)
            .padding(.bottom, max(20, m.safe.bottom))
            .frame(maxWidth: 480)
            .glassPane(shape)
            .overlay(alignment: .top) {
                shape.stroke(Glass.stroke, lineWidth: 1).mask(alignment: .top) { Rectangle().frame(height: 26) }
            }
            .foregroundStyle(.white)
            .offset(y: pull)
            .transition(.move(edge: .bottom))
        }
        .accessibilityAction(.escape, close)
    }
}

/// Hold the dice: choose which extreme to visit
struct ExtremesSheet: View {
    var model: AppModel
    var m: Metrics

    var body: some View {
        BottomSheet(title: "Random extreme", m: m, close: { model.showExtremes = false }) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(ExploreTheme.allCases) { t in
                    // themes with no place right now are greyed out
                    let none = model.exploreNow != nil && model.extremes(t).isEmpty
                    Button {
                        model.showExtremes = false
                        model.rollDice(t)
                    } label: {
                        Text(t.name).font(Type.inter(14, .medium))
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    }
                    .buttonStyle(RowStyle(fill: Glass.fill, pressed: Glass.hover, stroke: Glass.stroke))
                    .disabled(none)
                    .opacity(none ? 0.4 : 1)
                    .accessibilityIdentifier("extreme-\(t.id)")
                }
            }
        }
    }
}

/// One small timeline per day; picking one puts its hours on the timeline
struct DaysSheet: View {
    var model: AppModel
    var m: Metrics

    private struct Row: Identifiable {
        var time: Double?
        var name: String
        var note: String
        var hours: [HourSky]
        var min: Double
        var max: Double
        var id: Double { time ?? 0 }
    }

    var body: some View {
        let rows = self.rows
        // one scale for every row, so the days can be compared
        let temps = rows.flatMap { $0.hours.map(\.hour.temp) }
        let lo = temps.min() ?? 0
        let range = Swift.max((temps.max() ?? 0) - lo, 4)
        let full = CGFloat(rows.count) * 64 - 6

        BottomSheet(title: "Next days", m: m, close: { model.showDays = false }) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(rows) { r in
                        Button {
                            model.showDays = false
                            model.showDay(r.time)
                        } label: { row(r, lo: lo, range: range) }
                            .buttonStyle(RowStyle(fill: r.time == model.viewDay ? Glass.fill : Glass.row, pressed: Glass.hover,
                                                  stroke: r.time == model.viewDay ? .white : Glass.stroke))
                            .accessibilityLabel("\(r.name), \(r.note), low \(model.toUnit(r.min)), high \(model.toUnit(r.max))")
                            .accessibilityAddTraits(r.time == model.viewDay ? .isSelected : [])
                            .accessibilityIdentifier("day-\(rows.firstIndex { $0.id == r.id } ?? 0)")
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(full, m.size.height * 0.7, m.size.height - 140))
        }
    }

    private var rows: [Row] {
        guard let f = model.forecast, let now = f.next.first else { return [] }
        func row(_ time: Double?, _ name: String, _ note: String, _ hours: [Hour], _ min: Double?, _ max: Double?) -> Row {
            let t = hours.map(\.temp)
            return Row(time: time, name: name, note: note.capitalizedFirst, hours: hours.map(model.sky(for:)),
                       min: min ?? t.min() ?? 0, max: max ?? t.max() ?? 0)
        }
        let label = Conditions.condition(code: now.code, wind: now.wind, data: now.data).label
        return [row(nil, "Next 24 hours", label, f.next, nil, nil)] + f.days.enumerated().map { i, d in
            let c = Format.local(d.time, offset: f.offset)
            let note = ["\(c.day ?? 1) \(Format.month(c))", d.code.map(Conditions.label)].compactMap { $0 }.joined(separator: " · ")
            return row(d.time, i == 0 ? "Tomorrow" : Format.weekday(c), note, d.hours, d.min, d.max)
        }
    }

    private func row(_ r: Row, lo: Double, range: Double) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).font(Type.inter(14, .semibold))
                Text(r.note).font(Type.inter(11)).foregroundStyle(Glass.soft)
            }
            .lineLimit(1)
            .frame(width: 120, alignment: .leading)

            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(r.hours.indices, id: \.self) { i in
                    let s = r.hours[i]
                    RoundedRectangle(cornerRadius: 1)
                        .fill(LinearGradient(colors: [Color(s.timeColor), Color(s.tempColor)], startPoint: .bottom, endPoint: .top))
                        .overlay(RoundedRectangle(cornerRadius: 1).strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                        .frame(height: Swift.max(3, 34 * CGFloat(0.18 + (s.hour.temp - lo) / range * 0.82)))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34, alignment: .bottom)

            HStack(spacing: 4) {
                Text("\(model.toUnit(r.min))°").foregroundStyle(Glass.soft)
                Text("\(model.toUnit(r.max))°").font(Type.inter(13, .semibold).monospacedDigit())
            }
            .font(Type.inter(13).monospacedDigit())
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(height: 58)
    }
}

// MARK: - Search

/// Pinned places, saved scenes and the live extremes, until something is typed
struct SearchView: View {
    @Bindable var model: AppModel
    var m: Metrics

    @State private var query = ""
    @State private var results: [SearchResult]?
    @State private var failed = false
    @FocusState private var focused: Bool

    private var typed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                field
                Button(action: close) {
                    Icon(name: "close").frame(width: 48, height: 48).glassBox(24).contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Close search")
                .accessibilityIdentifier("close-search")
            }
            .padding(.top, m.topEdge - 2)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) { list }
                    .padding(.top, 10)
                    .padding(.bottom, max(24, m.safe.bottom))
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, m.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Color.clear.contentShape(Rectangle()).onTapGesture(perform: close) }
        .glassPane(Rectangle())
        .foregroundStyle(.white)
        .onAppear { focused = true }
        .accessibilityAction(.escape, close)
        .task(id: query) {
            guard typed.count >= 2 else { results = nil; failed = false; return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                let r = try await WeatherAPI.search(typed)
                guard !Task.isCancelled else { return }
                results = r
                failed = false
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                failed = true
            }
        }
    }

    private func close() { model.showSearch = false }

    private var field: some View {
        HStack(spacing: 10) {
            Icon(name: "search").opacity(0.6)
            TextField("", text: $query, prompt: Text("Search city").foregroundStyle(Glass.placeholder))
                .font(Type.inter(16, .medium)).tracking(0.64)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .tint(.white)
                .accessibilityLabel("City name")
                .accessibilityIdentifier("search-input")
                .onSubmit { if let r = results?.first { model.pick(Pin(r), from: "search") } }
        }
        .padding(.horizontal, 18)
        .frame(height: 48)
        .background(focused ? Glass.fill : .clear, in: Capsule())
        .glassBox(24)
        .contentShape(Capsule())
        .onTapGesture { focused = true }
    }

    @ViewBuilder
    private var list: some View {
        if typed.count >= 2, let results {
            if results.isEmpty { note(failed ? "Search unavailable" : "No cities found") }
            ForEach(results) { row(Pin($0), note: nil, from: "search") }
        } else {
            let places = model.pins.filter { $0.scene == nil }
            let scenes = model.pins.filter { $0.scene != nil }
            if !places.isEmpty {
                heading("Pinned")
                ForEach(places) { row($0, note: nil, from: "pin") }
            }
            if !scenes.isEmpty {
                heading("Saved scenes")
                ForEach(scenes) { p in
                    if let s = p.scene {
                        row(p, note: "\(s.time) · \(model.toUnit(s.temp))°\(model.unit.rawValue) · \(s.cond)", from: "scene",
                            sky: (RGB(hex: s.from), RGB(hex: s.to)))
                    }
                }
            }
            explore
        }
    }

    @ViewBuilder
    private var explore: some View {
        heading("Explore extremes, live")
        FlowLayout(spacing: 6) {
            ForEach(ExploreTheme.allCases) { t in
                let on = model.exploreTheme == t
                Button {
                    model.exploreTheme = t
                    Analytics.track("explore_theme", ["theme": t.id])
                } label: {
                    Text(t.name)
                        .font(Type.inter(12, .medium)).tracking(0.24)
                        .foregroundStyle(on ? Color(Tokens.inkDark) : .white)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(on ? Color.white : Glass.fill, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? .clear : Glass.stroke, lineWidth: 1))
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("theme-\(t.id)")
            }
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 8)

        if let now = model.exploreNow {
            let ranked = Explore.rank(model.exploreTheme, now)
            if ranked.isEmpty { note(model.exploreTheme.empty) }
            ForEach(ranked) { p in
                let s = HourSky(p.now.now, offset: p.now.offset, daylight: p.now.daylight, clock: model.clock)
                let temp = "\(model.toUnit(p.now.now.temp))°\(model.unit.rawValue)"
                row(Pin(p.place), note: [temp, p.condition.capitalizedFirst, p.detail].filter { !$0.isEmpty }.joined(separator: " · "),
                    from: "explore", sky: (s.timeColor, s.tempColor))
            }
        } else {
            note(model.exploreFailed ? "Explore unavailable" : "Looking around the world…")
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(Type.inter(9, .semibold)).tracking(2.25)
            .foregroundStyle(Glass.soft)
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text.uppercased())
            .font(Type.inter(11)).tracking(1.87)
            .foregroundStyle(Glass.soft)
            .padding(.horizontal, 18).padding(.vertical, 14)
    }

    /// A place: name and region, with a pin toggle on the right
    private func row(_ p: Pin, note: String?, from: String, sky: (RGB, RGB)? = nil) -> some View {
        let pinned = model.isPinned(p)
        return HStack(spacing: 0) {
            Button { model.pick(p, from: from) } label: {
                HStack(spacing: 12) {
                    if let sky {
                        CSSGradient(from: sky.0, to: sky.1)
                            .frame(width: 26, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Glass.stroke, lineWidth: 1))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.name.uppercased()).font(Type.inter(13, .semibold)).tracking(2.21)
                            .multilineTextAlignment(.leading)
                        let small = [note, p.region].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !small.isEmpty {
                            Text(small.uppercased()).font(Type.inter(10)).tracking(1.2)
                                .foregroundStyle(Glass.soft)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 18).padding(.trailing, 4).padding(.vertical, 13)
            }
            .buttonStyle(RowStyle(radius: 24))
            .accessibilityIdentifier("place-\(from)")

            Button {
                let on = model.togglePin(p)
                Analytics.track(on ? "pin" : "unpin", ["from": "search"])
            } label: {
                Icon(name: pinned ? "pin-fill" : "pin", size: 16)
                    .opacity(pinned ? 1 : 0.45)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .padding(.trailing, 4)
            .accessibilityLabel("\(pinned ? "Unpin" : "Pin") \(p.name)")
        }
    }
}

private extension View {
    /// the same faint glass as the toolbar buttons
    func glassBox(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(.white.opacity(0.03), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }
}

/// A row of pills that wraps
struct FlowLayout: Layout {
    var spacing: CGFloat

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            widest = max(widest, x + s.width)
            x += s.width + spacing
            line = max(line, s.height)
        }
        return (points, CGSize(width: widest, height: y + line))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, width: bounds.width).points) {
            v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
}
