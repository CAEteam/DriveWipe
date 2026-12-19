# Plan: USB Eraser — a SwiftUI macOS app to securely erase external USB drives

## Setup
- New project at `git_personal/USBEraser/` (SwiftUI, macOS 15+, Xcode 26.4), `git init`, branch `feature/001-usb-secure-erase-app`, this plan saved as `plans/001-usb-secure-erase-app.md`.
- App Sandbox off (DiskArbitration and `diskutil` need it); distribute signed with Developer ID and notarized, not via the App Store.

## Drive discovery (external only, never internal)
- `DriveMonitor` uses DiskArbitration callbacks (appeared / disappeared / changed) so the list updates live on plug and unplug.
- Keep a disk only if all hold: whole disk, `DeviceInternal == false`, protocol is USB, not a virtual disk image, not the boot disk or any disk backing a mounted system volume.
- Anything that fails a check is never shown, so it cannot be picked.
- Each drive shows: name, vendor/model, capacity, partition scheme, mounted volumes.

## Erase engine
- `EraseService` runs `/usr/sbin/diskutil` through `Process` and reads its output for progress.
- Format options: ExFAT (default, works on Mac and Windows), APFS, Mac OS Extended (Journaled), MS-DOS (FAT32); GUID scheme; name field.
- Security options: Quick (new partition map + format), 1-pass zeros, 1-pass random, 3-pass DoE; then format via `eraseDisk`.
- No 7-pass and 35-pass options: slow and no more useful on flash media.
- Before running, check the disk again by its media UUID so a swapped or renumbered drive is never erased.
- Keep the Mac awake during the erase (IOPMAssertion); show Cancel, and warn that a cancelled drive is left unusable until erased again.
- If `diskutil secureErase` needs root for some drives, add a privileged helper (SMAppService daemon with XPC) in phase 2 rather than asking for an admin password in a shell.

## UI (one window, Apple HIG)
- Toolbar: drive picker (popup with icon, name, size) and refresh.
- Empty state: `ContentUnavailableView` reading "Connect a USB drive".
- Drive card: icon, name, model, capacity bar, volumes.
- Options form: Name, Format, Security (grouped `Form` with sections and footer help text).
- Bottom bar: Eject (secondary) and Erase… (red, destructive).
- Confirmation sheet: names the drive and its size; Erase stays disabled until the user types the drive name.
- Progress sheet: determinate bar, current pass, time left; then a success or error alert, with Eject offered on success.
- System colors and SF Symbols, Dark Mode, VoiceOver labels, keyboard shortcuts (⌘E eject, ⌘⌫ erase).

## Honest limits (shown in the app's help text)
- On flash drives, wear leveling means overwrites cannot be guaranteed to reach every cell.
- The app says so plainly and suggests encrypting drives from the start.

## Testing
- Unit tests for the external-only filter using fake disk descriptions (internal, image, boot, USB).
- Unit tests for parsing `diskutil` progress output.
- Manual test on a spare USB stick: each format, Quick and 1-pass, eject, unplugging mid-way.
- Confirm by hand that no internal disk ever appears.
