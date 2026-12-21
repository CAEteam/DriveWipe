# Plan 004: Real progress, elapsed time, log, easier confirm, time estimates

Reported: an 18 TB zero fill sat at "1%" for over an hour with no elapsed time
and no way to tell whether anything was happening.

Cause: `diskutil secureErase` prints progress only in 10% steps (on 18 TB that's
1.8 TB, about 2.5 h), and the unmount step counts as 1% of the job, so the
bar shows 1% for hours.

## 1. Real progress, and a log
- Every 2 s, read the disk's `Bytes (Write)` counter from IOKit
  (IOBlockStorageDriver "Statistics"; no admin rights needed).
  Progress = bytes written since the step started ÷ (drive size × passes).
- Show "X of Y written · N MB/s" and the time left, worked out from the measured speed.
- If nothing has been written for 2 minutes, show a warning.
- A log with timestamps: options, each diskutil command, diskutil output lines,
  a progress line every minute, errors and the result.
  Kept in the app (Show Log sheet: copy, Show in Finder) and written to
  `~/Library/Logs/Drive Wipe/`.

## 2. Elapsed time
- Elapsed time ticks during the erase. The result says how long it took.

## 3. Easier confirmation
- Replace typing the drive name with a checkbox: "Erase everything on “X” (size).
  This can't be undone." Erase is enabled only once it's checked, and is never
  the default button.

## 4. Estimates before starting
- Assumed write speed from the drive type (IOKit "Medium Type": Rotational or
  Solid State) and the USB link speed, using the lower of the two.
  Unknown → 100 MB/s, labelled as a rough estimate.
- Each Security option shows its estimate (size × passes ÷ speed), as does the confirm sheet.

## Tests
- Speed and stall tracking, estimate maths and wording, and progress from bytes.
- The write counter can be read for the startup disk.
