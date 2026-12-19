<p align="center">
  <img src="DriveWipe/Assets.xcassets/AppIcon.appiconset/icon_256x256@1x.png" width="128" height="128" alt="Drive Wipe icon">
</p>

<h1 align="center">Drive Wipe</h1>

<p align="center">Securely erase USB drives on your Mac — and only USB drives.</p>

<p align="center">
  <a href="https://github.com/CAEteam/DriveWipe/releases/latest/download/DriveWipe.dmg"><b>Download for macOS</b></a>
  · Free and open source · Requires macOS 15 or later
</p>

---

Drive Wipe is a small, single-window Mac app with three steps, left to right:

1. **Drive:** pick the USB drive you plugged in.
2. **Options:** choose a name, a format (ExFAT, APFS, Mac OS Extended or FAT32) and how thoroughly to erase.
3. **Erase & Eject:** erase it, watch the progress, then eject it so it's safe to unplug.

## Built to be hard to misuse

- **Only external USB drives are ever listed.** Internal disks, the disk your Mac started from (even if it's on USB), disk images and APFS containers are never shown. If macOS doesn't say a disk is external and on USB, it's hidden.
- **You confirm twice.** First choose the drive, then type its name before erasing.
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

## Releasing

Releases use [semantic versioning](https://semver.org). Push a tag and GitHub Actions does the rest:

```sh
git tag v1.2.3 && git push origin v1.2.3
```

The [release workflow](.github/workflows/release.yml) runs the tests, then builds, signs, notarizes and staples the app and the DMG. It publishes `DriveWipe-1.2.3.dmg`, its SHA-256 checksum, and `DriveWipe.dmg` (always the latest version). It needs these repository secrets:

| Secret | Value |
| --- | --- |
| `MACOS_CERT_P12_BASE64` | Developer ID Application certificate and key, exported as `.p12`, base64-encoded |
| `MACOS_CERT_PASSWORD` | Password for that `.p12` |
| `APPLE_TEAM_ID` | Apple Developer team ID |
| `NOTARY_KEY_P8_BASE64` | App Store Connect API key (`.p8`), base64-encoded |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER_ID` | App Store Connect issuer ID |

To build a release on your own Mac instead, use `TEAM_ID=… NOTARY_PROFILE=… scripts/release.sh 1.2.3`.

## License

[MIT](LICENSE) © CAE Team
