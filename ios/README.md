<img src="../icons/icon.svg" width="96" alt="Huecast icon">

# Huecast for iPhone and iPad

A native SwiftUI version of [huecast.app](https://huecast.app/) with the same screens, colours, measurements and gestures. iOS 17 or later.

## Run

Needs Xcode 16 or later.

1. Open `ios/Huecast.xcodeproj`.
2. Pick the **Huecast iOS** scheme (plain Huecast is the Mac app) and a simulator, and press Run.
3. For a real device, choose your team in **Huecast iOS target → Signing & Capabilities**. The bundle id is `app.huecast.ios`.

## What's in it

- The sky: the same palette and particles as the web, following the real sunrise and sunset
- Timeline: drag to scrub, hold for the next 7 days
- Search with pinned places, saved scenes and **Explore extremes, live**
- Dice: tap for somewhere extreme right now, hold to choose which
- Tap the sky to hide the buttons; hold it for the wallpaper view
- Options: my location, next days, wallpaper, pin, save as scene, save as picture, share, how it works, units
- Offline: opens the last forecast of a place
- VoiceOver, reduced motion, landscape, iPad, and the web app's single keys on a hardware keyboard

Where it differs from the web, because it's an app:

- **Save as picture** goes to Photos
- **How it works** is a native page; **About Huecast** opens the website
- The dice on a saved scene opens a real place (the web opens made-up weather)

## Links

`huecast://?lat=40.4&lon=-3.7&name=Madrid` opens a place. The web's options work too: `city=random`, `wallpaper`, `wallpaper=info` and `demo` (`huecast://?demo&code=95&temp=24&hour=22&wind=40`).

Shared links point to `https://huecast.app/?…` and open the website. Opening them in the app needs an Associated Domains entitlement and an `apple-app-site-association` file on the site, both tied to your Apple team id.

## Analytics

Off by default. To send the same events as the Mac app, set the build settings `GA_MEASUREMENT_ID` and `GA_API_SECRET`, and declare the data in `Huecast/PrivacyInfo.xcprivacy` and in App Store Connect.

## Tests

`.github/workflows/ios.yml` builds the app and drives it on an iPhone and an iPad simulator; the screenshots are attached to each run. The sky engine's own tests are in `../macos` (`swift test`).

## Files

```
Huecast.xcodeproj
Huecast/
  AppModel.swift      state, loading, explore, pins, scenes (js/app.js)
  RootView.swift      the screen: toolbar, circle, words, keyboard
  TimelineBar.swift   the timeline
  Overlays.swift      menu, extremes and next days sheets, search
  HowView.swift       how it works (how.html)
  Picture.swift       save as picture, share (js/picture.js)
  Support.swift       fonts, colours, measurements (css/)
HuecastUITests/       taps, holds and drags, with screenshots
../macos/Sources/HuecastCore/   the sky engine, shared with the Mac app
../macos/Sources/Huecast/       SkyView, SceneView, SunView and LocationProvider are shared too
```
