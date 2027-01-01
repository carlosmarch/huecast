import SwiftUI
import WidgetKit
import HuecastCore

@main
struct HuecastWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "app.huecast.sky", intent: PlaceIntent.self, provider: Provider()) { entry in
            SkyWidgetView(entry: entry)
        }
        .configurationDisplayName("Sky")
        .description("The sky over a place, and the hours ahead.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
        // the sky measures itself from the edges
        .contentMarginsDisabled()
    }
}

struct SkyWidgetView: View {
    var entry: SkyEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.showsWidgetContainerBackground) private var showsSky

    private var sky: HourSky? { entry.skies.first }

    /// Dark words on pale skies, but only while the sky is there: StandBy
    /// and tinted Home Screens take it away
    private var ink: Ink {
        Ink(dark: showsSky && rendering == .fullColor && (sky?.luminance ?? 0) > 0.55)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: CircularView(entry: entry)
            case .accessoryRectangular: RectangularView(entry: entry)
            case .accessoryInline: InlineView(entry: entry)
            case .systemMedium: medium
            case .systemLarge: large
            default: CentreColumn(entry: entry, ink: ink, circle: 46).padding(12)
            }
        }
        .foregroundStyle(ink.main)
        .widgetURL(entry.url)
        .containerBackground(for: .widget) {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline: Color.clear
            default: SkyBackground(sky: sky, ink: ink)
            }
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            CentreColumn(entry: entry, ink: ink, circle: 46).frame(width: 120)
            if !entry.skies.isEmpty {
                HoursAhead(entry: entry, ink: ink, count: 13)
            }
        }
        .padding(14)
    }

    private var large: some View {
        VStack(spacing: 12) {
            CentreColumn(entry: entry, ink: ink, circle: 84, text: 12).frame(maxHeight: .infinity)
            if !entry.skies.isEmpty {
                HoursAhead(entry: entry, ink: ink, count: Provider.bars).frame(height: 118)
            }
        }
        .padding(16)
    }
}

/// The app's screen, small: condition, sun or moon, temperature, place
private struct CentreColumn: View {
    var entry: SkyEntry
    var ink: Ink
    var circle: CGFloat
    var text: CGFloat = 9

    var body: some View {
        VStack(spacing: 0) {
            line(sky?.condition.label ?? (entry.place == nil ? "open Huecast" : "no signal"), .bold)
            Spacer(minLength: 6)
            if let sky {
                StillSun(state: sky.sun(edge: ink.dark), size: circle).widgetAccentable()
            } else {
                Circle().strokeBorder(ink.soft, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: circle, height: circle)
            }
            Spacer(minLength: 6)
            if let sky {
                let degrees = entry.unit.value(sky.hour.temp)
                Text("\(degrees)°")
                    .font(Type.montserrat(circle * 0.66, .light).monospacedDigit())
                    // centres the number, not the number and its sign
                    .padding(.leading, circle * 0.2)
                    .accessibilityLabel("\(degrees) degrees")
                    .padding(.bottom, 2)
            }
            line(entry.place?.label ?? " ", .semibold)
        }
        .frame(maxWidth: .infinity)
        .shadow(color: shade, radius: 5, y: 1)
    }

    private var sky: HourSky? { entry.skies.first }

    /// As in the app: keeps white words readable over mid-bright skies
    private var shade: Color {
        let lum = sky?.luminance ?? 0
        return .black.opacity(lum > 0.3 && lum <= 0.55 ? 0.18 : 0)
    }

    private func line(_ s: String, _ w: Type.Weight) -> some View {
        Text(s.uppercased())
            .font(Type.montserrat(text, w)).tracking(text * 0.16)
            .lineLimit(1).minimumScaleFactor(0.65)
    }
}

/// The next hours as bars, with the lowest and highest temperature
private struct HoursAhead: View {
    var entry: SkyEntry
    var ink: Ink
    var count: Int

    var body: some View {
        let skies = Array(entry.skies.prefix(count))
        let temps = skies.map(\.hour.temp)
        let low = entry.unit.value(temps.min() ?? 0), high = entry.unit.value(temps.max() ?? 0)
        VStack(spacing: 0) {
            HStack {
                Text("LOW \(low)°")
                Spacer()
                Text("HIGH \(high)°")
            }
            .font(Type.montserrat(9, .semibold)).tracking(1)
            .foregroundStyle(ink.soft)
            BarsView(skies: skies, selected: 0, ink: ink, gap: 3, padTop: 28, padBottom: 24, lineBottom: 17, ticks: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next \(count) hours: from \(low) to \(high) degrees")
    }
}

/// The gradient and its weather, standing still
private struct SkyBackground: View {
    var sky: HourSky?
    var ink: Ink

    var body: some View {
        if let sky {
            let engine = SceneEngine()
            ZStack {
                CSSGradient(from: sky.timeColor, to: sky.tempColor)
                Color(Tokens.veil).opacity(sky.condition.fx.darken)
                Canvas { ctx, size in
                    // cloud bands cross the circle, a little above the middle
                    engine.anchor = size.height * 0.24...size.height * 0.56
                    engine.set(sky.scene, instant: true)
                    engine.draw(ctx, size: size, time: 1, still: true)
                }
                .blendMode(ink.dark ? .exclusion : .normal)
            }
        } else {
            CSSGradient(from: Tokens.bgRaised, to: Tokens.bg)
        }
    }
}

/// SunView without its animations, which a widget can't run
private struct StillSun: View {
    var state: SunState
    var size: CGFloat

    var body: some View {
        Group {
            if state.kind == .moon {
                Circle().fill(.white.opacity(0.2))
                    .overlay(Circle().strokeBorder(.white, lineWidth: max(1.5, size * 0.058)))
            } else {
                Circle().fill(.white.opacity(state.veiled ? 0.78 : 1))
                    .blur(radius: state.veiled ? 1 : 0)
                    .overlay(Circle().strokeBorder(.black.opacity(state.edge ? 0.05 : 0), lineWidth: 1))
            }
        }
        .frame(width: size, height: size)
        .background { if state.intensity.shining { glow(state.intensity.blazing ? 4 : 3.2) } }
        .background { if state.halo > 0 { halo } }
        .accessibilityHidden(true)
    }

    private func glow(_ k: CGFloat) -> some View {
        Circle().fill(RadialGradient(stops: [
            .init(color: .white.opacity(0.65), location: 0.3),
            .init(color: .white.opacity(0.22), location: 0.55),
            .init(color: .white.opacity(0), location: 1),
        ], center: .center, startRadius: 0, endRadius: size * k / 2))
        .frame(width: size * k, height: size * k)
    }

    /// closer in than the app's, to fit
    private var halo: some View {
        Circle().strokeBorder(.white.opacity(0.3 * state.halo), lineWidth: 2)
            .frame(width: size * 1.9, height: size * 1.9)
    }
}

// MARK: - Lock Screen

private extension SkyEntry {
    var symbol: String { skies.first.map { $0.hour.isDay ? "sun.max.fill" : "moon" } ?? "circle.dashed" }
    var degrees: String { skies.first.map { "\(unit.value($0.hour.temp))°" } ?? "–" }
    var condition: String {
        skies.first?.condition.label.capitalizedFirst ?? (place == nil ? "Open Huecast" : "No signal")
    }
}

private struct CircularView: View {
    var entry: SkyEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: entry.symbol).font(.system(size: 13)).widgetAccentable()
                Text(entry.degrees).font(Type.montserrat(19, .semibold)).minimumScaleFactor(0.7).lineLimit(1)
            }
            .padding(6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.degrees), \(entry.condition)")
    }
}

private struct RectangularView: View {
    var entry: SkyEntry

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                Image(systemName: entry.symbol).font(.system(size: 15)).widgetAccentable()
                Text(entry.degrees).font(Type.montserrat(22, .semibold)).fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.place?.label.city ?? "Huecast").font(Type.montserrat(14, .bold)).widgetAccentable()
                Text(entry.condition).font(Type.montserrat(12))
                if let low = temps.min(), let high = temps.max() {
                    Text("\(entry.unit.value(low))° – \(entry.unit.value(high))°")
                        .font(Type.montserrat(12)).opacity(0.7)
                        .accessibilityLabel("from \(entry.unit.value(low)) to \(entry.unit.value(high)) degrees")
                }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }

    private var temps: [Double] { entry.skies.map(\.hour.temp) }
}

/// The line above the clock
private struct InlineView: View {
    var entry: SkyEntry

    var body: some View {
        if entry.skies.isEmpty {
            Label(entry.condition, systemImage: entry.symbol)
        } else {
            Label("\(entry.degrees) \(entry.condition)", systemImage: entry.symbol)
        }
    }
}
