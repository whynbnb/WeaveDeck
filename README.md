# SwiftVibe

macOS 路径管理工具（Swift / SwiftUI / SPM）

## 功能

- **双界面**
  - 主窗口：完整管理界面
  - 菜单栏：快速打开最近路径、显示主窗口
- **统一路径库**
  - 项目 / 工作区仅作为类型标签
  - 支持自定义标签筛选
- **设置**
  - 主题：跟随系统 / 浅色 / 深色
  - 语言：跟随系统 / English / 简体中文
  - 终端：设置中手动扫描或指定，默认使用系统 Terminal

## 要求

- macOS 13+
- Swift 5.9+
- Xcode Command Line Tools

## 运行

```bash
swift run SwiftVibe
```

## 数据存储

```
~/Library/Application Support/SwiftVibe/appdata.json
```

## 结构

```
Sources/SwiftVibe/
├── App/
├── Models/
├── Services/
├── ViewModels/
├── Views/
└── Resources/
```
