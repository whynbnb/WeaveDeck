<p align="center">
  <img src="docs/icon.png" width="128" alt="WeaveDeck icon">
</p>

# WeaveDeck

> Vibe Coding而成（DeepSeek V4.1 Flash 1017 / OpenCode）

[English](README.md) | [简体中文](README.zh-CN.md)

A macOS path manager for local Git projects, built with SwiftUI.

## Features

- **Two surfaces**: a full main window plus a menu-bar menu for quick access.
- **One flat library**: projects stay flat; logical workspaces are explicit groups.
- **Scan directories**: discover Git repos, rescan anytime, and exclude projects you don't want.
- **Rich filters and sorting**: tags, favorites, path/remote/work-tree state; tags, repo-created and last-commit time.
- **Git at a glance**: latest tag, commits since that tag, and a dirty-working-tree flag inline.
- **Fast launches**: Git info is cached and refreshed silently in the background; manual refresh is always available.
- **Open your way**: Terminal, iTerm, herdr, or any detected editor.

## Requirements

- macOS 15+
- Swift 6 (Xcode 16+ or a Swift 6 toolchain)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you build with Xcode

## Run with Xcode

```bash
xcodegen generate
open WeaveDeck.xcodeproj
```

Command line:

```bash
xcodebuild -scheme WeaveDeck -configuration Debug build
```

## Run with SPM

A bare `swift run` binary is not a `.app` and may misplace the menu-bar item. Use the packaging script instead:

```bash
./scripts/run-spm-app.sh          # debug
./scripts/run-spm-app.sh release  # release
```

It builds with SwiftPM, wraps the binary in `WeaveDeck.app`, and launches it.

## Data

```
~/Library/Application Support/WeaveDeck/
```

## License

MIT © 2026 0x574859 — see [LICENSE](LICENSE).

## Structure

```
App/Info.plist           # bundle metadata, icon, entitlements reference
project.yml              # XcodeGen -> WeaveDeck.xcodeproj
Sources/WeaveDeck/       # App, Models, Services, ViewModels, Views, Resources
scripts/run-spm-app.sh   # SPM build + .app packaging
```
