# Wipe

Standalone iOS app that wipes an app's Keychain items, iCloud key-value keys and local files using the jinsb engine.

## What it does

Wipe removes the stored data of a chosen iOS app:

- Keychain items
- iCloud key-value store keys
- Local files of the app

It works without tweaks or permanent injection. Wipe-only.

## How it works

1. Wipe lists the installed user apps.
2. You pick a target app. Wipe starts it in the background if needed.
3. The jinsb engine injects into the running app and prepares its threads.
4. The engine wipes the target app's Keychain entries, iCloud key-value keys and local files.
5. The target app is resumed.

Wipe uses three engine slots per run. If all three are used, close and reopen Wipe.

Apps that ship with iOS are not supported. The target app must be installed as a user app.

## Download

The latest unsigned arm64e IPA is on the [Releases](https://github.com/mjeq1/Wipe/releases) page.

Install it with your preferred method (Sideloading, AltStore, etc.). LiveContainer does not work.

## Build from source

Requirements: GitHub Actions runner `xcode-27`. Bundle id: `com.example.wipe`.

1. Push to `main` or run the workflow manually.
2. Download the unsigned IPA from the `latest` release.

Or build locally:

```
TEAM=<apple team id> BID=<bundle id> ./build.sh
```

## Project structure

```
.
├── jinsb/              # injected code (engine)
├── tools/              # helper scripts
├── assets/             # app icon
├── build.sh            # build script
└── .github/workflows/  # GitHub Actions workflow
```

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).
