# Separate Mouse & Trackpad Scrolling

A tiny, zero-dependency native Swift menu bar utility for macOS that gives your **trackpad natural scrolling** while keeping your **mouse wheel traditional (non-natural)**.

## Why

macOS stores scroll direction in a single global preference (`com.apple.swipescrolldirection`). Toggling **Natural scrolling** in **System Settings → Trackpad** also flips **System Settings → Mouse**, and vice versa.

## How It Works

1. Keep macOS **Natural scrolling** turned **ON** (so the trackpad scrolls naturally).
2. `SeparateScroll.app` registers a CoreGraphics event tap (`CGEvent.tapCreate`) for `scrollWheel` events.
3. For each scroll event, it inspects `scrollWheelEventIsContinuous`:
   - **Trackpad** (continuous gesture scrolling, `1`) → passed through untouched.
   - **Mouse wheel** (discrete notched clicks, `0`) → negates the vertical scroll deltas (`deltaAxis1`, `fixedPtDeltaAxis1`, `pointDeltaAxis1`), and optionally horizontal deltas (`axis2`).

The entire core logic is ~90 lines of Swift in [`Sources/ScrollInterceptor.swift`](Sources/ScrollInterceptor.swift).

> **Note:** Apple's Magic Mouse emits continuous touch-surface scroll events like a trackpad, so this utility targets standard notched scroll-wheel mice.

## Install

1. Download the latest `SeparateScroll-*-universal.dmg` (or `.zip`) from [GitHub Releases](https://github.com/dorkitude/separate-mouse-and-trackpad-scrolling/releases).
2. Drag **SeparateScroll.app** into `/Applications` and launch it.
3. Grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility** (required by macOS for any app that intercepts `CGEventTap` input events).
4. Make sure **System Settings → Trackpad → Scroll & Zoom → Natural scrolling** is **ON**.
5. Optionally click the mouse icon in the menu bar to enable **Launch at Login** or choose **Hide Menu Bar Icon…** to run completely silently in the background. *(Re-open `SeparateScroll.app` from Spotlight or `/Applications` anytime to bring the menu bar icon back.)*

## Build from Source

Requires macOS 13+ and Apple Command Line Tools (`xcode-select --install`). No Xcode project or third-party dependencies needed.

```bash
./scripts/build.sh
open build/SeparateScroll.app
```

### Signed & Notarized Release

```bash
# Requires a "Developer ID Application" certificate in Keychain
VERSION=0.1.0 ./scripts/release.sh

# With Apple notarization (after `xcrun notarytool store-credentials ...`)
VERSION=0.1.0 NOTARY_PROFILE=notary-profile ./scripts/release.sh
```

## License

[MIT](LICENSE)
