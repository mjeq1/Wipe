# Wipe

Wipe is a standalone iOS app (not a fork of jinsb) that does one thing: delete the local data of an app, so the next install starts fresh.

It uses the injection engine of [jinsb](https://github.com/34306/jinsb) (GPL-3.0). Wipe has no tweaks, no themes, no script sources and no settings.

## Download

The latest unsigned IPA is on the [Releases page](https://github.com/mjeq1/Wipe/releases/latest): [Wipe.ipa](https://github.com/mjeq1/Wipe/releases/download/latest/Wipe.ipa). Sign it with a tool that keeps the arm64e slice, then install it.

## What a wipe does

1. Starts the SpringBoard call channel of the jinsb engine (kernel session, arm64e).
2. Enters the selected app with an app engine (same technique as jinsb).
3. Inside the app process, with the app's own identity and entitlements:
   - deletes the app's Keychain items (generic passwords, internet passwords, certificates, keys, identities; non-synchronizable and synchronizable) in the app's default access group and in each Keychain access group the app is entitled to;
   - removes every key from the app's `NSUbiquitousKeyValueStore` and calls `synchronize`.
4. Closes the app and deletes the app's data containers (app and its extensions), plus known leftovers (`Library/Caches/<bundle>`, `Library/Preferences/<bundle>.plist`, `Library/HTTPStorages/<bundle>`, `Library/SplashBoard/Snapshots/<bundle>`).

After the wipe, delete the app from the Home Screen and install it again. Do not open it again before deleting it.

## What a wipe does not do

- Data on the developer's servers, iCloud Drive / CloudKit, or push notification state.
- Shared App Group containers (iOS deletes them when the app is deleted).
- Keychain items in access groups the app is not entitled to.
- Up to 3 apps per launch of Wipe (the engine has 3 app slots).

## Requirements

- iOS 27.0 - 27.2.1 (same as jinsb).
- Build: macOS with Xcode 27 (iOS 27 SDK).
- Install: an IPA signed with a certificate that keeps the arm64e slice (same as jinsb). Wipe does not work in LiveContainer.

## Build

The jinsb engine source is fetched by `tools/fetch_engine.sh` from the pinned commit `ef64bc1da0b5a7c4dfd2688b069d7d4484129487` of 34306/jinsb into git-ignored paths (`jinsb/AppEngine`, `jinsb/terminus`, engine files, `jinsb.xcodeproj`). The Wipe sources in `jinsb/` are not overwritten.

    TEAM=<apple team id> BID=<bundle id> ./build.sh

The app is built as `out/jinsb.app` (display name `Wipe`).

## GitHub Actions

`.github/workflows/build.yml` runs on `xcode-27` (Xcode 27, iOS 27 SDK): it fetches the engine, builds arm64e with code signing disabled, packages `Wipe.ipa`, uploads it as the `Wipe-ipa` artifact and updates the `latest` release asset.

## Credits and license

- Injection engine, kernel layer and app engine: [34306/jinsb](https://github.com/34306/jinsb) (GPL-3.0), with its `terminus` kernel library (GPL-3.0) and third-party components.
- Wipe-specific code: Script.m (wipe), AppInject.m (app list and injection), Wipe.m / WipeUI.m (bootstrap, file cleanup, screen).

License: GNU GPL v3.0. See `LICENSE`.
