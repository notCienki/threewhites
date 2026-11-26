<p align="center">
  <img src="docs/images/hero.png" alt="ThreeWhites" width="100%">
</p>

# ThreeWhites

A small iPhone app for powerlifters. You film a set, the app follows the plate on the bar
and tells you how fast the bar moved, what path it took and whether each rep would pass
under IPF rules. Three white lights = good lift. That's where the name comes from.

I built it for my own training and competition prep. Everything runs on the phone:
no account, no server, your videos stay in your gallery.

## What it does

- **Record or import a set** – film with the built-in camera (lens picker, exposure, 4K, torch)
  or pick a video from Photos.
- **Tracks the bar** – the plate is found automatically; if it's not, you tap on it once.
- **Speed for every rep** – mean and peak velocity, velocity loss across the set, range of motion,
  sticking point and sideways bar drift.
- **IPF verdict** – in "IPF rules" mode every rep gets three lights for squat, bench press
  and deadlift (pause on the chest, depth, lockout and so on).
- **Fix mistakes** – point at the plate again or remove a rep the app counted by accident.
- **History and records** – sets grouped by day, record plates, best sets, estimated 1RM
  and a load–velocity chart.
- **Share** – export the clip with the bar path drawn over it.
- Polish and English, light and dark theme.

<p align="center">
  <img src="docs/images/themes.png" alt="Light and dark theme" width="60%">
</p>

<p align="center">
  <img src="docs/images/screens.png" alt="Screens" width="100%">
</p>

## How it works (short version)

1. Find the plate in the first frames (Vision + motion), or use the user's tap.
2. Follow it frame by frame with template matching.
3. Clean up the path, split it into sets and reps.
4. Convert pixels to metres using the real plate size (45 cm).
5. Compute the metrics and check the IPF criteria (body pose from Vision helps with depth and lockout).

Best results: film **from the side**, phone **still** (tripod or something to lean it on),
roughly at **bar height**, with the whole plate and the whole lifter in frame.

## Tech

- Swift 6, SwiftUI (iOS 26), SwiftData
- AVFoundation, Vision, Core Image, Swift Charts
- Swift Testing, test-first
- Project generated with XcodeGen

```
ios/
  ThreeWhitesKit/      analysis engine: tracking, reps, metrics, IPF rules
  ThreeWhitesCore/     app logic: sessions, history, records, sharing
  ThreeWhitesDesign/   colours, type, lights, shared components
  App/                 the iOS app (screens, camera)
lab/                   Python prototypes used while building the tracker
design/icon/           app icon
```

## Running it

You need Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cd ios/App
xcodegen
open ThreeWhites.xcodeproj
```

Tests (each package on its own):

```sh
cd ios/ThreeWhitesKit && swift test
cd ios/ThreeWhitesCore && swift test
cd ios/ThreeWhitesDesign && swift test
```

## Status

Personal project, early days. It works on my iPhone and I'm testing it at the gym.
Next on the list: a trained plate detector for harder camera angles, live plate detection
in the camera, and TestFlight for a couple of friends.

It's a training tool, not an official judge – treat the lights as a hint.
