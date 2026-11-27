# TODO

- [x] Open rebuilt Orbit.app from Finder/Launch Services; verify process lifetime, status-item scene, shortcut registration, and panel handoff.
- [ ] Physically verify Option + Space opens the radial palette, Escape closes it, and an action runs on a selected Finder image; the UI bridge did not deliver the shortcut event or expose the accessory panel.
- [ ] Verify Accessibility selection reading in Finder and at least two other apps; refine the Finder AX tree traversal from observed output.
- [ ] Add large-image safeguards, cancellation, and progress reporting.
- [ ] Add PDF merge/split, measured optimization, DOCX embedding/extraction boundaries, and document metadata.
- [ ] Add additional local text utilities and URL QR/title actions.
- [ ] Add batch file selection and conversion support.
- [x] Add Finder Sync extension target and bookmark-based handoff.
- [x] Implement login item and accessibility permission status UI.
- [ ] Verify Finder extension enablement and login-item approval on the desktop.
- [ ] Package, sign, and test on the macOS 14 minimum.
