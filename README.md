# SwiftVibe

macOS 项目管理工具（Swift / SwiftUI / SPM）

## 功能

- **双界面模式**
  - 主窗口：完整管理界面
  - 菜单栏：快速打开最近项目、切换模式、显示主窗口
- **双项目模式**
  - **Project**：单个 Git 项目
  - **Workspace**：围绕同一主题的多个 Git 项目集合
- **设置**
  - 主题：跟随系统 / 浅色 / 深色
  - 语言：跟随系统 / English / 简体中文
  - 终端：扫描本机终端或手动指定，保存后用于快速打开项目

## 要求

- macOS 13+
- Swift 5.9+
- Xcode Command Line Tools

## 运行

```bash
cd /Users/tom/Downloads/SwiftVibe
swift run SwiftVibe
```

或：

```bash
chmod +x run-swift.sh
./run-swift.sh
```

## 数据存储

配置与项目列表保存在：

```
~/Library/Application Support/SwiftVibe/appdata.json
```

## 结构

```
Sources/SwiftVibe/
├── App/                 # 应用入口、AppDelegate
├── Models/              # Project / Workspace / Settings / Terminal
├── Services/            # 持久化、终端扫描、Git、启动终端
├── ViewModels/          # AppStore
├── Views/               # 主窗口、菜单栏、设置、编辑器
└── Resources/           # Info.plist 等
```

## 使用提示

1. 首次启动会自动扫描常见终端（Terminal、iTerm、Warp 等）
2. 在设置中可重新扫描或手动添加 `.app`
3. 项目支持双击 / 终端按钮 / 菜单栏最近项快速打开
4. Workspace 可绑定多个 Project，一键打开首个项目目录
