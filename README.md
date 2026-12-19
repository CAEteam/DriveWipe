# USB Eraser

A small SwiftUI macOS app that securely erases **external USB drives only**.

- One window: pick the plugged-in drive, choose name / format / security, Erase or Eject.
- Internal disks, the startup disk (even if it's on USB), disk images and APFS containers are never listed.
- The drive is checked again just before each erase step, so a swapped drive is never erased.
- Erasing uses `diskutil secureErase` (zero, random or 3-pass DoE overwrite), then `diskutil eraseDisk` (GPT).

## Build

```sh
brew install xcodegen   # once
xcodegen generate
open USBEraser.xcodeproj
```

Run the tests with `xcodebuild -scheme USBEraser -destination 'platform=macOS' test`.

Requires macOS 15+. The App Sandbox is off (DiskArbitration and diskutil need it), so distribute
with a Developer ID signature and notarization, not the Mac App Store. Set your own bundle ID in `project.yml`.

## Limits

Flash drives use wear leveling, so overwriting can't guarantee every old block is gone.
For sensitive data, also encrypt the drive when you first set it up.
