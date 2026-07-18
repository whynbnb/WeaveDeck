# SwiftVibe

macOS 路径管理工具（Swift / SwiftUI）

## 功能

- **双界面**
  - 主窗口：完整管理界面
  - 菜单栏：最近添加 / 常启动、显示主窗口
- **统一路径库**
  - 项目 / 工作区作为类型标签
  - 自定义标签筛选
- **打开方式**
  - 终端打开
  - herdr（已运行则 focus/create workspace）
- **设置**
  - 外观 / 终端·herdr / 启动计数（分 Tab）

## 要求

- macOS 13+
- Xcode 15+（发版与日常推荐）
- 可选：Swift 5.9+（SPM 开发）

## 运行（推荐：Xcode）

```bash
xcodegen generate
open SwiftVibe.xcodeproj
```

命令行构建：

```bash
xcodegen generate
xcodebuild -scheme SwiftVibe -configuration Debug build
open DerivedData/Build/Products/Debug/SwiftVibe.app
```

## 运行（SPM 开发）

裸 `swift run` 得到的是可执行文件，不是 `.app`，在较新 macOS 上菜单栏状态项位置/行为可能异常。  
请用打包脚本：

```bash
./scripts/run-spm-app.sh
# 或 release：
./scripts/run-spm-app.sh release
```

脚本会 `swift build`，把产物包成 `SwiftVibe.app` 再 `open`。

## 数据存储

```
~/Library/Application Support/SwiftVibe/appdata.json
```

## 结构

```
App/Info.plist
project.yml                 # XcodeGen → SwiftVibe.xcodeproj
Sources/SwiftVibe/
├── App/
├── Models/
├── Services/
├── ViewModels/
├── Views/
└── Resources/
scripts/run-spm-app.sh      # SPM → .app 启动
```
