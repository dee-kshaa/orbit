# Development status

Updated: 2026-11-27

## Support

- Minimum deployment target: macOS 14 Sonoma.
- Universal app executable: Intel `x86_64` and Apple Silicon `arm64`.
- CI covers macOS 15 on Intel and Apple Silicon, plus macOS 26 on Apple Silicon. The macOS 14 deployment target is compile-checked; GitHub-hosted macOS 14 runners are retired, so runtime CI does not currently cover that version.

## Implemented

- Menu bar app lifecycle, floating radial palette, keyboard navigation, Escape dismissal, and outside-click dismissal.
- Carbon global shortcut with an editable setting.
- Accessibility selection detection where the frontmost app exposes it; optional clipboard fallback.
- File picker that keeps the palette open and updates its action set from the selected file type.
- Local image info, PNG/JPEG conversion, resizing, compression, and image-to-PDF.
- PDF page rendering to PNG; file and folder info, duplicate, ZIP, and folder-size actions.
- Text statistics and copy; URL cleanup, copy, and `.webloc` save.
- Finder Sync extension with bookmark-based file handoff.
- Settings for shortcut, appearance, output folder, image quality, clipboard fallback, Accessibility status, and launch at login.

## Root causes fixed

- Startup failures seen inside a restricted shell came from AppKit/Launch Services being blocked by that shell sandbox; the app bundle itself launched normally through Finder/Launch Services.
- Synchronous ImageIO pixel-dimension reads blocked context detection on some files. Context classification now uses file type and defers pixel decoding to explicit image actions.
- File chooser clicks were treated as outside clicks. Orbit now suspends outside-click dismissal while the chooser is active and discards stale queued clicks after it closes.
- Choosing a file showed file details but left the palette context as unknown. Orbit now classifies the selected URL and refreshes actions for that file type.
- The first clean GitHub Actions builds exposed an undeclared `ripgrep` dependency in the bundle-verification scripts. Replaced it with macOS's built-in `grep` and reran the full matrix successfully.

## Validation

- SwiftPM tests: 9 passed, 0 failed locally on macOS 26.5 Apple Silicon; 9 passed on each of macOS 15 Intel, macOS 15 Apple Silicon, and macOS 26 Apple Silicon in GitHub Actions.
- Local release build: universal executable and strict app-bundle verification passed after clearing File Provider/Finder metadata injected into the bundle.
- The latest app was launched through Launch Services and remained running. The user confirmed the palette stays open after file selection.
- `.github/workflows/macos.yml` runs tests and a universal build on macOS 15 Intel, macOS 15 Apple Silicon, and macOS 26 Apple Silicon. Latest GitHub Actions run passed all three jobs.

## Limitations

- The local build is ad-hoc signed and not notarized. A Developer ID signed and notarized release is not provided.
- Accessibility selection is best-effort and depends on the frontmost app's accessibility tree.
- Finder Sync and launch-at-login require user enablement in System Settings.
- Physical global-shortcut delivery and behavior across every Mac model/app have not been verified. The shortcut is configurable, and the menu bar item provides an alternate way to open the palette.
- macOS 14 is the deployment minimum but is not available as a GitHub-hosted runner for runtime CI.
