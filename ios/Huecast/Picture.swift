import SwiftUI
import UIKit
import Photos
import HuecastCore

/// The screen as a picture: the sky, its weather, the circle, the words and
/// the timeline. The toolbar is left out: the picture is about the weather
@MainActor
struct Picture {
    private let view: PictureView

    init?(model: AppModel, m: Metrics, ink: Ink, sunFrame: CGRect) {
        guard model.isReady, let sky = model.current else { return nil }
        view = PictureView(model: model, m: m, ink: ink, sky: sky, sunFrame: sunFrame)
    }

    /// A PNG file, named after the place and its time
    private func file(_ name: String) throws -> URL {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        let url = URL.temporaryDirectory.appending(path: name)
        try png.write(to: url, options: .atomic)
        return url
    }

    /// Into the photo library
    func save(_ model: AppModel) {
        guard let url = try? file(model.pictureName) else { model.showToast("Could not save the picture"); return }
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                model.showToast("Allow Photos access in Settings")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
                Analytics.track("save_picture", ["method": "photos"])
                model.showToast("Picture saved")
            } catch {
                model.showToast("Could not save the picture")
            }
        }
    }

    /// The share sheet, with the picture, a line of text and the link
    func share(_ model: AppModel) {
        var items: [Any] = [model.shareText, model.shareLink]
        if let url = try? file(model.pictureName) { items.insert(url, at: 0) }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, done, _, _ in
            if done { Task { @MainActor in Analytics.track("share", ["method": "native_picture"]) } }
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        // iPad shows it as a popover, from the options button
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: view.m.size.width - view.m.gutter - 44, y: view.m.topEdge, width: 44, height: 44)
        }
        top.present(sheet, animated: true)
    }
}

private struct PictureView: View {
    var model: AppModel
    var m: Metrics
    var ink: Ink
    var sky: HourSky
    var sunFrame: CGRect

    var body: some View {
        let engine = SceneEngine()
        engine.anchor = sunFrame.minY...max(sunFrame.maxY, sunFrame.minY)
        engine.set(sky.scene, instant: true)
        let lum = sky.luminance

        return ZStack {
            CSSGradient(from: sky.timeColor, to: sky.tempColor)
            Color(Tokens.veil).opacity(sky.condition.fx.darken)
            Canvas { ctx, size in engine.draw(ctx, size: size, time: 1, still: true) }
                .blendMode(ink.dark ? .exclusion : .normal)
            CentreView(model: model, m: m, ink: ink, wallpaper: model.mode == .wallpaper)
                .shadow(color: .black.opacity(lum > 0.3 && lum <= 0.55 ? 0.18 : 0), radius: 7, y: 1)
            if model.mode != .wallpaper {
                TimelineBar(model: model, m: m, ink: ink).frame(maxHeight: .infinity, alignment: .bottom)
            }
            Text("HUECAST")
                .font(Type.montserrat(9, .bold)).tracking(3.15)
                .opacity(0.7)
                // clear of the Dynamic Island when it's used as a wallpaper
                .padding(.top, m.topEdge)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(ink.main)
        .frame(width: m.size.width, height: m.size.height)
        .coordinateSpace(name: "app")
        .environment(\.colorScheme, ink.dark ? .light : .dark)
    }
}
