# Plan 003: Demo mode and CI screenshots

CI has no USB drive, so screenshots need a demo mode.

## Demo mode (Debug builds only, `#if DEBUG`)
- Turned on by the launch argument `-DemoScene <choose|options|erasing|done>`.
  `-DemoAppearance light|dark` picks the appearance.
- Shows two fake USB drives that pass the real external-only filter, instead of DiskArbitration.
- Erase steps go to a simulated runner instead of diskutil, and Eject is simulated too.
  Nothing in demo mode can reach a real disk, and Release builds contain none of this code.
- The `erasing` and `done` scenes open in a fixed state (42% with time left, or finished),
  so screenshots look the same every run.

## Screenshots
- New UI test target `DriveWipeUITests` with its own `DriveWipeScreenshots` scheme,
  so the normal unit-test run stays fast and needs no extra permissions.
- One test per scene, in light and dark. Each saves the window as an XCTest attachment.
- `scripts/screenshots.sh <dir>` runs those tests, exports the attachments
  (`xcresulttool export attachments`) and names them `<scene>-<appearance>.png`.
- CI: a `screenshots` job after `test` uploads them as an artifact.
- README: add `docs/screenshot.png`, taken from the first CI artifact.

## Tests
- Unit tests: the demo drives pass `DriveFilter`, and the simulated runner finishes and can be stopped.
