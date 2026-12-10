<p align="center">
  <img src="docs/icon.png" width="128" alt="WeaveDeck 图标">
</p>

# WeaveDeck

> Vibe Coding而成（DeepSeek V4.1 Flash 1017 / OpenCode）

[English](README.md) | 简体中文

一个用 SwiftUI 编写的 macOS 本地 Git 项目管理器。

## 功能

- **双界面**：完整的主窗口，加上菜单栏快捷菜单。
- **扁平路径库**：项目保持扁平，逻辑工作区作为显式分组。
- **扫描目录**：自动发现 Git 仓库，可随时重新扫描，也可排除不想加入的项目。
- **筛选与排序**：按标签、收藏、路径/远程/工作区状态筛选；按标签时间、仓库创建时间、最后提交时间排序。
- **Git 信息一目了然**：行内显示最新标签、距该标签的提交数，以及工作区是否有改动。
- **启动即快**：Git 信息本地缓存，后台静默刷新，随时可手动强制刷新。
- **多种打开方式**：终端、iTerm、herdr，或任意已识别的编辑器。

## 要求

- macOS 15+
- Swift 6（Xcode 16+ 或 Swift 6 工具链）
- 使用 Xcode 构建时需要 [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## 使用 Xcode 运行

```bash
xcodegen generate
open WeaveDeck.xcodeproj
```

命令行构建：

```bash
xcodebuild -scheme WeaveDeck -configuration Debug build
```

## 使用 SPM 运行

裸 `swift run` 得到的是可执行文件而非 `.app`，菜单栏图标可能显示异常。请使用打包脚本：

```bash
./scripts/run-spm-app.sh          # debug
./scripts/run-spm-app.sh release  # release
```

脚本会 `swift build`，把产物包成 `WeaveDeck.app` 并启动。

## 数据存储

```
~/Library/Application Support/WeaveDeck/
```

## 开源许可

MIT © 2026 0x574859，详见 [LICENSE](LICENSE)。

## 结构

```
App/Info.plist           # bundle 元数据、图标、entitlements 引用
project.yml              # XcodeGen -> WeaveDeck.xcodeproj
Sources/WeaveDeck/       # App、Models、Services、ViewModels、Views、Resources
scripts/run-spm-app.sh   # SPM 构建与 .app 打包
```
