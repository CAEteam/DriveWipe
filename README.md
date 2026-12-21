<p align="center">
  <img src="DriveWipe/Assets.xcassets/AppIcon.appiconset/icon_256x256@1x.png" width="128" height="128" alt="Drive Wipe icon">
</p>

<h1 align="center">Drive Wipe</h1>

<p align="center">Securely erase USB drives on your Mac — and only USB drives.</p>

<p align="center">
  <a href="https://github.com/CAEteam/DriveWipe/releases/latest/download/DriveWipe.dmg"><b>Download for macOS</b></a>
  · Free and open source · Requires macOS 15 or later
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
    <img src="docs/screenshot-light.png" width="840" alt="Drive Wipe: a USB drive chosen in step 1, erase options in step 2, and Erase and Eject in step 3">
  </picture>
</p>

---

Drive Wipe is a small, single-window Mac app with three steps, left to right:

1. **Drive:** pick the USB drive you plugged in.
2. **Options:** choose a name, a format (ExFAT, APFS, Mac OS Extended or FAT32) and how thoroughly to erase.
3. **Erase & Eject:** erase it, watch the progress, then eject it so it's safe to unplug.

Each Security option shows how long it should take on the chosen drive. During an erase you see the elapsed time, how much has been written, the real write speed and the time left. **Show Log** lists every step and message, and each erase's log is also saved to `~/Library/Logs/Drive Wipe/`.

## Built to be hard to misuse

- **Only external USB drives are ever listed.** Internal disks, the disk your Mac started from (even if it's on USB), disk images and APFS containers are never shown. If macOS doesn't say a disk is external and on USB, it's hidden.
- **You confirm twice.** First choose the drive, then tick a box naming it before Erase is enabled.
- **The drive is checked again right before each step,** so a drive that was swapped or renumbered is never erased.
- **Your Mac stays awake** while erasing, and the app won't quit in the middle of an erase.

## Erase options

| Option | What it does |
| --- | --- |
| Quick | New partition map and format. Old data can still be recovered with special tools. |
| Zero Fill (1 pass) | Writes zeros over the whole drive, then formats it. Good for most needs. |
| Random Fill (1 pass) | Writes random data over the whole drive, then formats it. |
| Three Passes | US DoE three-pass overwrite. Takes about three times as long. |

Erasing uses macOS's own `diskutil secureErase` and `diskutil eraseDisk` (GUID partition map).

### Limits

Flash drives (USB sticks, SSDs, SD cards) move data around inside themselves (wear leveling), so no overwrite can promise to reach every old copy. For sensitive data, also encrypt the drive when you first set it up.

## Install

Download **DriveWipe.dmg** from the [latest release](https://github.com/CAEteam/DriveWipe/releases/latest), open it, and drag **Drive Wipe** to Applications. Releases are signed with a Developer ID and notarized by Apple.

## Build from source

```sh
brew install xcodegen
xcodegen generate          # after changing project.yml
open DriveWipe.xcodeproj
```

Run the tests:

```sh
xcodebuild -project DriveWipe.xcodeproj -scheme DriveWipe -destination 'platform=macOS' test
```

The App Sandbox is off, because DiskArbitration and `diskutil` need direct disk access. That's why the app ships outside the Mac App Store.

## Screenshots and demo mode

Debug builds have a demo mode with two fake USB drives, a simulated erase and a simulated eject, so nothing can reach a real disk. Release builds don't include it.

```sh
open "build/Build/Products/Debug/Drive Wipe.app" --args -DemoScene options -DemoAppearance dark
```

Scenes: `choose`, `options`, `erasing`, `done`. CI runs `scripts/screenshots.sh`, which captures every scene in light and dark, and uploads them as the `screenshots` artifact. Running it on your own Mac needs UI automation turned on once: `automationmodetool enable-automationmode-without-authentication`.

## Releasing

Releases use [semantic versioning](https://semver.org) and are signed on a maintainer's Mac. The signing certificate and notarization key never leave that Mac's Keychain, and GitHub holds no signing secrets. CI on GitHub only builds and tests.

One-time setup: a Developer ID Application certificate in your Keychain, plus a saved notarization key:

```sh
xcrun notarytool store-credentials drivewipe --key AuthKey_XXXX.p8 --key-id KEYID --issuer ISSUERID
```

Then, from an up-to-date `main`:

```sh
scripts/publish.sh 1.2.3
```

This runs the tests, then builds, signs, notarizes and staples the app and the DMG. It then tags `v1.2.3` and publishes a GitHub release with `DriveWipe-1.2.3.dmg`, its SHA-256 checksum, and `DriveWipe.dmg` (always the latest version). To build a DMG without publishing it, use `scripts/release.sh 1.2.3`.

## License

[MIT](LICENSE) © CAE Team
