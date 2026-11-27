# Orbit

Orbit is an open-source macOS menu bar app with a radial launcher for local image, PDF, text, URL, and file actions. It is written in Swift and uses Apple frameworks only; the project has no third-party package dependencies.

## Compatibility

- macOS 14 Sonoma or newer.
- Intel Macs (`x86_64`) and Apple Silicon Macs (`arm64`). The app build is universal and the build script verifies both slices.
- The GitHub Actions matrix builds and tests on macOS 15 Intel, macOS 15 Apple Silicon, and macOS 26 Apple Silicon. macOS 14 is the deployment target, but GitHub-hosted macOS 14 runners have been retired, so that OS version is not runtime-tested in CI. See [GitHub's runner image list](https://github.com/actions/runner-images).

This is a compatibility target, not a claim that every Mac model and third-party app has been tested. Context detection depends on what the frontmost app exposes to Accessibility.

## Build from source

Requirements: a Mac, Xcode 16 or newer with the macOS SDK, and Git.

```sh
git clone https://github.com/dee-kshaa/orbit.git
cd orbit
bash scripts/build-app.sh
```

The script builds `build/Orbit.app`, signs it locally with an ad-hoc signature, and verifies its bundle metadata, executable, architectures, and signature. This project does not currently publish a Developer ID signed or notarized installer; build it from source on your Mac.

Run the unit tests with:

```sh
swift test
```

The CI workflow repeats the tests and universal app build on its macOS matrix for pushes and pull requests.

## Open Orbit

Orbit is a menu bar app, so opening it does not create a regular app window. Click the Orbit menu bar icon and choose **Open Orbit**, or use the default **Option–Space** shortcut. You can change the shortcut in Orbit Settings.

Accessibility is optional. Enable Orbit in **System Settings → Privacy & Security → Accessibility** if you want it to read selected text or selected items from apps that expose that information. The clipboard fallback is off by default and can be enabled in Settings.

To add Orbit's Finder contextual menu, enable its extension under **System Settings → General → Login Items & Extensions → Finder Extensions**. Orbit's **Choose File** action lets you select a local item when the current app does not expose a selection.

Actions save new output files to the configured output folder (Downloads by default), avoid overwriting existing files, and preserve the source file.

## Signing note

The build script uses an ad-hoc signature for local development. It is not notarized and is not a signed release installer. If you distribute a packaged app in the future, it should be Developer ID signed and notarized.

## Project notes

- [Architecture](ARCHITECTURE.md)
- [Development status and limitations](DEVELOPMENT_STATUS.md)
- [TODO](TODO.md)
- [Changelog](CHANGELOG.md)
- [MIT License](LICENSE)
