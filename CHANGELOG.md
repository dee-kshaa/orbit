# Changelog

## 0.1.0 — 2026-11-26

- Initial native macOS app, radial panel, menu bar shell, Carbon shortcut, settings, and local image/file actions.

## 0.2.0 — 2026-11-27

- Added Accessibility/clipboard context detection, editable global shortcut, image/PDF/file/URL/text action registry, verified local image/PDF transformations, ZIP validation, and fixture tests.
- Added an Xcode project and reproducible app-bundle build script.
- Added a Finder Sync contextual menu and transient bookmark handoff.
- Added login-item registration and settings status.
- Added bundle integrity checks and Carbon shortcut diagnostics. Confirmed Finder/Launch Services startup outside the Codex shell sandbox.
- Fixed palette dismissal during accessory-app key-window transitions and removed blocking ImageIO reads from main-thread context classification.
