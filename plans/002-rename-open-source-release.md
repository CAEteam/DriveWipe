# Plan: Rename to Drive Wipe, open-source it, sign and release it, list it on caeteam.com

## 1. Rename (USB Eraser → Drive Wipe)
- Rename the local folder `git_personal/USBEraser` to `git_personal/drive-wipe`.
- Code and project names become `DriveWipe`: Xcode project and scheme, module, targets, tests.
- "Drive Wipe" (with a space) appears only where people see it: the app file `Drive Wipe.app`, the window title, menus, and the website.
- Bundle ID becomes `com.caeteam.drivewipe`; the test target gets `com.caeteam.drivewipe.tests`.
- Save this plan as `plans/002-rename-open-source-release.md`.
- Work on branch `feature/002-rename-open-source-release`.

## 2. App icon
- Unzip `Disk_Erase_AppIcon.zip` into `DriveWipe/Assets.xcassets/AppIcon.appiconset` and keep the zip out of the repo.
- Turn on the app icon in `project.yml`, then check it in the Dock and Finder after building.

## 3. GitHub: CAEteam/DriveWipe (already exists, public, MIT, with a starter commit)
- Add the repo as `origin` and put the local history on top of its `main`.
- Keep the repo's MIT LICENSE and combine the two `.gitignore` files.
- Push the feature branch, open a PR, let CI pass, then merge into `main`.
- README covers what the app does, its safety rules, a screenshot, install and build steps, and its limits.

## 4. CI (GitHub Actions)
- `ci.yml`: on every PR and push to `main`, run XcodeGen, build, and the unit tests on a macOS runner with Xcode 26.
- `release.yml`: runs when a `vX.Y.Z` tag is pushed:
  - Set the version from the tag and the build number from the CI run.
  - Archive, then sign with the Developer ID certificate and the hardened runtime.
  - Notarize with `notarytool` and staple the app.
  - Build `DriveWipe-X.Y.Z.dmg` with an Applications shortcut, sign it, notarize it and staple it.
  - Publish a GitHub Release with the DMG and its SHA-256 checksum.
- Repo secrets you'll need to add:
  - The Developer ID certificate as a `.p12` file, plus its password.
  - An App Store Connect API key (issuer ID, key ID and the `.p8` file).
- Add `scripts/release-local.sh` that does the same signed, notarized DMG build on this Mac, as a fallback.
- Versions: start at `v0.1.0` until a real USB drive has been erased successfully, then tag `v1.0.0`.

## 5. Signing caveat
- The only Developer ID certificate on this Mac is "Maven Blueprint LLC (QS6HUP6CEJ)".
- Gatekeeper and the "Get Info" window will show that name, not CAE Team.
- Either use it as is, or get a CAE Team Developer ID first.

## 6. caeteam.com: new "Free & Open Source Apps" section
- Repo `cae-team-site`; save this part as `plans/003-free-open-source-apps.md` on branch `feature/003-free-open-source-apps`.
- Add a section to `public/index.html` with one card per app.
- Drive Wipe's card has the icon, a one-line description, "Requires macOS 15", a Download button, and a "View source on GitHub" link.
- The Download button points at `releases/latest/download/DriveWipe.dmg`, so new releases need no website change. The release workflow also uploads a copy named `DriveWipe.dmg`.
- Match the existing `assets/site.css` design, add a nav link, and check the layout at phone and desktop widths.
- Deploy with `./deploy.sh` only after you've seen it locally.

## Order and confirmations
- Steps 1–2 run locally first. I'll ask before the first push to the public repo and before merging.
- After that: CI; you add the secrets; tag `v0.1.0`; check the DMG installs cleanly on this Mac.
- Then the website changes, which I'll ask about before deploying.

## Decision (2026-12-19): sign releases locally only
- No signing secrets on GitHub. `release.yml` is removed, and CI only builds and tests.
- `scripts/publish.sh X.Y.Z` runs on the maintainer's Mac: tests, sign, notarize, staple, tag, then a GitHub release.
- Notarization uses a Keychain profile (`xcrun notarytool store-credentials drivewipe`).
- The GitHub repo uses SHA-256 object IDs, so CI checks out by hand (`actions/checkout` can't fetch these repos).
