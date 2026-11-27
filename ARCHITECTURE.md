# Orbit architecture

Orbit is a native SwiftUI/AppKit menu bar utility. Its app shell, context providers, radial presentation, action registry, and action execution are separate layers so new context sources and local actions can be added independently.

## Current structure

- `OrbitApp` and `AppDelegate`: accessory application lifecycle and menu bar item.
- `GlobalShortcutManager`: Carbon hot-key registration, isolated from UI.
- `RadialMenuController` and `RadialMenuView`: floating AppKit panel hosting SwiftUI.
- `OrbitContext`, `OrbitAction`, `ActionRegistry`: context/action contracts and dynamic filtering.
- `ImageActionExecutor` and `ImageProcessingEngine`: ImageIO/Core Image transformations, raster PDF output, verified output files, and safe collision handling.
- `PDFProcessingEngine`: local PDF page rasterization through Quartz and PNG export.
- `FileActionExecutor`: duplicate, ZIP via `/usr/bin/ditto` plus `/usr/bin/unzip` validation, and folder-size operations.
- `TextActionExecutor` and `URLActionExecutor`: deterministic local text statistics/copy and URL cleaning/`.webloc` save.
- `OrbitFinderExtension`: Finder Sync contextual menu scoped to the user's home folder, using transient URL bookmarks to pass selections to the main app.
- `SettingsView`: basic shortcut, appearance, output-folder, and startup preferences.
- Broad PDF/document/text actions remain planned. Current PDF support renders pages to PNG; there is no PDF compressor or DOCX pipeline yet.

## Decisions

- macOS 14 minimum; native frameworks only; Swift Package Manager for repeatable builds.
- The app is bundled by `scripts/build-app.sh` as an accessory `.app`.
- File outputs are new files in the configured output directory and use collision-safe names. Source files are read only.
- Context discovery must be explicit and confidence-bearing. Clipboard access is a fallback, not a silent substitute.
- Accessibility and Finder extension integration remain separate providers, because they have different permissions and availability.

## Known limits

- Finder Sync must be enabled in System Settings → General → Login Items & Extensions → Finder Extensions. Its current scope is the user's home directory; external volumes are not covered.
- Accessibility selection remains best effort and depends on each app's AX tree.
- Login item registration requires Orbit to be installed in Applications and may require approval in System Settings.
- The app is ad-hoc signed locally; Developer ID signing/notarization remain.
