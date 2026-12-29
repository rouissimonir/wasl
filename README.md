# Wasl — وَصْل

Native iPhone and iPad app for remembering the next ayah.

The Xcode project lives in [`ios/`](ios/README.md). Build status and remaining device checks are in [`BUILD_STATUS.md`](BUILD_STATUS.md).

## Quick start

Requires macOS and Xcode with an iOS 17 or later SDK.

```bash
cd ios
xcodebuild -resolvePackageDependencies -project Wasl.xcodeproj -scheme Wasl
xcodebuild -project Wasl.xcodeproj -scheme Wasl -destination 'platform=iOS Simulator,name=iPhone 27.2' build
```

Open `ios/Wasl.xcodeproj` in Xcode, select the shared `Wasl` scheme, and run on an iPhone or iPad simulator.
