import SwiftUI
import HuecastCore

/// Low · now · high and one small sky per hour, its height the
/// temperature. Drag to scrub: the bars under the finger swell. Hold for
/// the next days
struct TimelineBar: View {
    var model: AppModel
    var m: Metrics
    var ink: Ink

    @State private var fingerX: CGFloat?
    @State private var active = false
    @State private var press: Press?
    @State private var shrinkTask: Task<Void, Never>?

    /// a finger on the track
    private struct Press {
        var before: Int
        var hold: Task<Void, Never>?
        var held = false // the sheet opened: ignore the rest of this touch
    }

    private let maxWidth: CGFloat = 560
    private var clean: Bool { model.mode == .clean }

    var body: some View {
        VStack(spacing: m.headGap) {
            head
                .opacity(clean && !active ? 0 : 1)
                .offset(y: clean && !active ? 6 : 0)
            GeometryReader { g in
                BarsView(skies: model.skies, selected: model.selected, fingerX: fingerX, ink: ink,
                         gap: 3, padTop: 14, padBottom: m.trackPadBottom, lineBottom: m.lineBottom, ticks: m.wide)
                    .contentShape(Rectangle())
                    .gesture(scrub(width: g.size.width))
            }
            .frame(height: active ? m.trackActive : clean ? m.trackClean : m.trackHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Forecast hour")
            .accessibilityHint("Hold for the next days")
            .accessibilityValue(spoken)
            .accessibilityIdentifier("timeline")
            .accessibilityAdjustableAction { d in
                switch d {
                case .increment: model.select(model.selected + 1)
                case .decrement: model.select(model.selected - 1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Next days") { model.openDays() }
        }
        .frame(maxWidth: maxWidth)
        .padding(.horizontal, m.gutter)
        .padding(.bottom, m.timelineBottom)
        .animation(ease(0.35), value: active)
        .animation(ease(0.35), value: clean)
        .defersSystemGestures(on: .bottom)
    }

    private var head: some View {
        let range = model.range
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("LOW \(model.toUnit(range.min))°")
                .font(Type.montserrat(9).monospacedDigit()).tracking(1.35)
                .foregroundStyle(ink.soft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(active || clean ? 0 : 1)
            Text(model.hourLabel.uppercased())
                .font(Type.montserrat(10, .semibold).monospacedDigit()).tracking(2)
                .foregroundStyle(ink.main)
                .roll(model.hourLabel, model.rollDirection)
                .scaleEffect(active ? 1.25 : 1)
                .fixedSize()
                .accessibilityIdentifier("hour")
            Text("HIGH \(model.toUnit(range.max))°")
                .font(Type.montserrat(9).monospacedDigit()).tracking(1.35)
                .foregroundStyle(ink.soft)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .opacity(active || clean ? 0 : 1)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.55) { openDays() }
    }

    private var spoken: String {
        guard let c = model.current else { return "" }
        let feels = c.hour.feels.map { ", feels like \(model.toUnit($0))" } ?? ""
        let when = model.selected == 0 && model.viewDay == nil ? "now" : "\(Format.pad(c.local.hour)):00"
        return "\(when), \(model.toUnit(c.hour.temp)) degrees\(feels), \(c.condition.label)"
    }

    private func openDays() {
        guard model.hasDays else { return }
        Haptic.hold()
        model.openDays()
    }

    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if press == nil { begin() }
                guard press?.held == false else { return }
                if hypot(v.translation.width, v.translation.height) > 10 { press?.hold?.cancel() }
                withAnimation(ease(0.18)) { fingerX = v.location.x }
                let bars = BarsView.layout(count: model.skies.count, width: width, gap: 3, fingerX: v.location.x)
                let i = bars.firstIndex { v.location.x < $0.x + $0.width + 1.5 } ?? bars.count - 1
                if i != model.selected {
                    Haptic.tick()
                    model.select(i)
                }
            }
            .onEnded { _ in
                let held = press?.held ?? false
                press?.hold?.cancel()
                press = nil
                // stay big for a moment so the result can be read
                shrink(after: held ? 0 : 0.7)
            }
    }

    private func begin() {
        shrinkTask?.cancel()
        Analytics.trackOnce("use_timeline", ["input": "touch"])
        Haptic.selection.prepare()
        active = true
        var p = Press(before: model.selected)
        p.hold = Task {
            try? await Task.sleep(for: .seconds(0.55))
            guard !Task.isCancelled, let before = press?.before, model.hasDays else { return }
            // the press moved the sky to the hour under the finger: put it back
            press?.held = true
            shrink(after: 0)
            model.select(before)
            openDays()
        }
        press = p
    }

    private func shrink(after delay: Double) {
        shrinkTask?.cancel()
        shrinkTask = Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            active = false
            withAnimation(ease(0.18)) { fingerX = nil }
        }
    }
}
