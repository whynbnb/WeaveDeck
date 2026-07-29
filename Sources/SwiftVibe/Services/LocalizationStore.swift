import Foundation
import SwiftUI

@MainActor
final class LocalizationStore: ObservableObject {
    @Published var language: AppLanguage = .system

    func text(_ key: String) -> String {
        let table: [String: [String: String]] = [
            "app.name": ["en": "SwiftVibe", "zh-Hans": "SwiftVibe"],
            "app.subtitle": [
                "en": "Path Manager",
                "zh-Hans": "路径管理"
            ],
            "kind.project": ["en": "Project", "zh-Hans": "项目"],
            "kind.workspace": ["en": "Workspace", "zh-Hans": "工作区"],
            "nav.library": ["en": "Library", "zh-Hans": "库"],
            "search.placeholder": ["en": "Search", "zh-Hans": "搜索"],
            "nav.type": ["en": "Type", "zh-Hans": "类型"],
            "nav.tags": ["en": "Tags", "zh-Hans": "标签"],
            "nav.settings": ["en": "Settings", "zh-Hans": "设置"],
            "filter.all.types": ["en": "All Types", "zh-Hans": "全部类型"],
            "filter.all.tags": ["en": "All Tags", "zh-Hans": "全部标签"],
            "tags.empty": ["en": "No tags yet", "zh-Hans": "暂无标签"],
            "tags.placeholder": ["en": "New tag", "zh-Hans": "新标签"],
            "tags.add": ["en": "Add Tag", "zh-Hans": "添加标签"],
            "action.add": ["en": "Add", "zh-Hans": "添加"],
            "action.edit": ["en": "Edit", "zh-Hans": "编辑"],
            "action.delete": ["en": "Delete", "zh-Hans": "删除"],
            "action.open": ["en": "Open", "zh-Hans": "打开"],
            "action.open.terminal": ["en": "Open in Terminal", "zh-Hans": "在终端打开"],
            "action.open.herdr": ["en": "Open in herdr", "zh-Hans": "在 herdr 中打开"],
            "action.open.finder": ["en": "Reveal in Finder", "zh-Hans": "在 Finder 中显示"],
            "action.open.editor": ["en": "Open in Editor", "zh-Hans": "在编辑器打开"],
            "action.open.editor.named": ["en": "Open in", "zh-Hans": "用"],
            "settings.herdr": ["en": "herdr", "zh-Hans": "herdr"],
            "settings.herdr.enable": ["en": "Enable herdr", "zh-Hans": "启用 herdr"],
            "settings.herdr.path": ["en": "herdr Path", "zh-Hans": "herdr 路径"],
            "settings.herdr.path.hint": [
                "en": "Leave empty to auto-detect (Homebrew / PATH).",
                "zh-Hans": "留空则自动查找（Homebrew / PATH）。"
            ],
            "settings.herdr.session": [
                "en": "Use named session (herdr --session)",
                "zh-Hans": "使用命名会话（herdr --session）"
            ],
            "settings.herdr.status.ok": ["en": "herdr found", "zh-Hans": "已找到 herdr"],
            "settings.herdr.status.missing": [
                "en": "herdr not found — install: brew install herdr",
                "zh-Hans": "未找到 herdr — 安装：brew install herdr"
            ],
            "herdr.focused": [
                "en": "Focused herdr workspace",
                "zh-Hans": "已切换到 herdr 工作区"
            ],
            "herdr.created": [
                "en": "Created herdr workspace",
                "zh-Hans": "已创建 herdr 工作区"
            ],
            "menu.herdr": ["en": "herdr", "zh-Hans": "herdr"],
            "herdr.session.start": [
                "en": "Start herdr",
                "zh-Hans": "启动 herdr"
            ],
            "herdr.session.focus": [
                "en": "Focus herdr",
                "zh-Hans": "聚焦 herdr"
            ],
            "herdr.session.stop": [
                "en": "Stop herdr",
                "zh-Hans": "停止 herdr"
            ],
            "herdr.session.idle": [
                "en": "No session running",
                "zh-Hans": "当前无会话"
            ],
            "herdr.session.running": [
                "en": "Running",
                "zh-Hans": "运行中"
            ],
            "herdr.session.running.count": [
                "en": "{n} sessions running",
                "zh-Hans": "{n} 个会话运行中"
            ],
            "herdr.session.default": [
                "en": "default",
                "zh-Hans": "默认"
            ],
            "herdr.session.started": [
                "en": "Started herdr in terminal",
                "zh-Hans": "已在终端启动 herdr"
            ],
            "herdr.session.focused": [
                "en": "Focused herdr session",
                "zh-Hans": "已聚焦 herdr 会话"
            ],
            "herdr.session.stopped": [
                "en": "Stopped herdr session",
                "zh-Hans": "已停止 herdr 会话"
            ],
            "action.scan.terminals": ["en": "Scan Terminals", "zh-Hans": "扫描终端"],
            "action.add.terminal": ["en": "Add Terminal Manually", "zh-Hans": "手动添加终端"],
            "action.scan.editors": ["en": "Scan Editors", "zh-Hans": "扫描编辑器"],
            "action.add.editor": ["en": "Add Editor Manually", "zh-Hans": "手动添加编辑器"],
            "action.set.default": ["en": "Set Default", "zh-Hans": "设为默认"],
            "action.save": ["en": "Save", "zh-Hans": "保存"],
            "action.cancel": ["en": "Cancel", "zh-Hans": "取消"],
            "action.choose.folder": ["en": "Choose Folder", "zh-Hans": "选择文件夹"],
            "action.show.window": ["en": "Show Main Window", "zh-Hans": "显示主窗口"],
            "action.quit": ["en": "Quit", "zh-Hans": "退出"],
            "empty.entries": [
                "en": "No paths yet. Add a project or workspace path to get started.",
                "zh-Hans": "还没有路径。添加项目或工作区路径开始使用。"
            ],
            "drop.hint": [
                "en": "Drop folder to add",
                "zh-Hans": "拖入文件夹以添加"
            ],
            "drop.invalid": [
                "en": "Please drop a folder",
                "zh-Hans": "请拖入文件夹"
            ],
            "drop.duplicate": [
                "en": "This path is already added",
                "zh-Hans": "该路径已添加"
            ],
            "field.name": ["en": "Name", "zh-Hans": "名称"],
            "field.path": ["en": "Path", "zh-Hans": "路径"],
            "field.notes": ["en": "Notes", "zh-Hans": "备注"],
            "field.kind": ["en": "Type", "zh-Hans": "类型"],
            "field.tags": ["en": "Tags", "zh-Hans": "标签"],
            "settings.general": ["en": "General", "zh-Hans": "通用"],
            "settings.appearance": ["en": "Appearance", "zh-Hans": "外观"],
            "settings.tab.launchers": ["en": "Launch", "zh-Hans": "启动"],
            "settings.tab.git": ["en": "Git Hosts", "zh-Hans": "Git 主机"],
            "settings.githosts": ["en": "Gitea / Forgejo", "zh-Hans": "Gitea / Forgejo"],
            "settings.githost.hint": [
                "en": "Add local or remote Gitea/Forgejo via base URL + access token. Tokens are stored in Keychain.",
                "zh-Hans": "通过 Base URL + Access Token 添加本地或远端 Gitea/Forgejo。Token 保存在钥匙串。"
            ],
            "settings.githost.empty": [
                "en": "No Git hosts yet.",
                "zh-Hans": "还没有 Git 主机。"
            ],
            "action.add.githost": ["en": "Add Git Host", "zh-Hans": "添加 Git 主机"],
            "dialog.add.githost": ["en": "Add Git Host", "zh-Hans": "添加 Git 主机"],
            "dialog.edit.githost": ["en": "Edit Git Host", "zh-Hans": "编辑 Git 主机"],
            "githost.kind": ["en": "Type", "zh-Hans": "类型"],
            "githost.baseurl": ["en": "Base URL", "zh-Hans": "Base URL"],
            "githost.token": ["en": "Access Token", "zh-Hans": "Access Token"],
            "githost.token.keep": [
                "en": "Leave blank to keep existing token",
                "zh-Hans": "留空则保留原 Token"
            ],
            "githost.owner": ["en": "Default owner (user/org)", "zh-Hans": "默认所有者（用户/组织）"],
            "githost.owner.hint": [
                "en": "Empty = token user. Org login for organization repos.",
                "zh-Hans": "留空=Token 用户。填写组织名则在该组织下建库。"
            ],
            "githost.test": ["en": "Test Connection", "zh-Hans": "测试连接"],
            "githost.test.ok": ["en": "Connected as", "zh-Hans": "已连接，用户"],
            "githost.no.token": ["en": "No token", "zh-Hans": "无 Token"],
            "githost.error.token": [
                "en": "Access token missing — add it in Settings → Git Hosts",
                "zh-Hans": "缺少 Access Token — 请在 设置 → Git 主机 中添加"
            ],
            "githost.created": ["en": "Created repository", "zh-Hans": "已创建仓库"],
            "action.create.remote": ["en": "Create Remote Repo", "zh-Hans": "创建远程仓库"],
            "dialog.create.remote": ["en": "Create Remote Repository", "zh-Hans": "创建远程仓库"],
            "githost.repo.name": ["en": "Repository name", "zh-Hans": "仓库名"],
            "githost.private": ["en": "Private", "zh-Hans": "私有"],
            "githost.set.origin": ["en": "Set local git origin", "zh-Hans": "设置本地 origin"],
            "githost.host": ["en": "Host", "zh-Hans": "主机"],
            "settings.terminals": ["en": "Terminals", "zh-Hans": "终端"],
            "settings.editors": ["en": "Editors", "zh-Hans": "编辑器"],
            "settings.editors.hint": [
                "en": "Scan for VS Code, Cursor, Zed, Xcode, and more — or add an app manually.",
                "zh-Hans": "扫描 VS Code、Cursor、Zed、Xcode 等，或手动添加应用。"
            ],
            "settings.editors.empty": [
                "en": "No editors yet — scan or add one.",
                "zh-Hans": "还没有编辑器 — 请扫描或手动添加。"
            ],
            "settings.default.editor": ["en": "Default Editor", "zh-Hans": "默认编辑器"],
            "settings.default.editor.none": ["en": "None", "zh-Hans": "无"],
            "dialog.add.editor": ["en": "Add Editor", "zh-Hans": "添加编辑器"],
            "settings.theme": ["en": "Theme", "zh-Hans": "主题"],
            "settings.theme.system": ["en": "System", "zh-Hans": "跟随系统"],
            "settings.theme.light": ["en": "Light", "zh-Hans": "浅色"],
            "settings.theme.dark": ["en": "Dark", "zh-Hans": "深色"],
            "settings.language": ["en": "Language", "zh-Hans": "语言"],
            "settings.language.system": ["en": "System", "zh-Hans": "跟随系统"],
            "settings.language.english": ["en": "English", "zh-Hans": "English"],
            "settings.language.chinese": ["en": "简体中文", "zh-Hans": "简体中文"],
            "settings.menubar": ["en": "Show menu bar icon", "zh-Hans": "显示菜单栏图标"],
            "settings.menubar.click": ["en": "Menu item click action", "zh-Hans": "菜单项点击动作"],
            "settings.menubar.click.hint": [
                "en": "The default method is first and marked with ★ in each path submenu.",
                "zh-Hans": "展开路径 › 后，带 ★ 且排在最前的就是默认打开方式。"
            ],
            "settings.menubar.click.terminal": ["en": "Open in Terminal", "zh-Hans": "在终端打开"],
            "settings.menubar.click.herdr": ["en": "Open in herdr", "zh-Hans": "在 herdr 中打开"],
            "settings.menubar.click.finder": ["en": "Reveal in Finder", "zh-Hans": "在 Finder 中显示"],
            "settings.menubar.click.default.mark": ["en": "Default", "zh-Hans": "默认"],
            "settings.menubar.recent.limit": [
                "en": "Recently Added count",
                "zh-Hans": "最近添加条数"
            ],
            "settings.menubar.frequent.limit": [
                "en": "Frequently Opened count",
                "zh-Hans": "常启动条数"
            ],
            "settings.menubar.limits.hint": [
                "en": "How many paths appear in each menu bar section (1–20).",
                "zh-Hans": "菜单栏各分区显示的路径数量（1–20）。"
            ],
            "settings.default.terminal": ["en": "Default Terminal", "zh-Hans": "默认终端"],
            "settings.scan.hint": [
                "en": "Scan installed terminal apps, or add one manually for quick project open.",
                "zh-Hans": "扫描已安装的终端应用，或手动指定，用于路径快速打开。"
            ],
            "status.git": ["en": "Git", "zh-Hans": "Git"],
            "status.not.git": ["en": "Not a Git repo", "zh-Hans": "非 Git 仓库"],
            "status.missing": ["en": "Path missing", "zh-Hans": "路径不存在"],
            "status.branch": ["en": "Branch", "zh-Hans": "分支"],
            "dialog.add.entry": ["en": "Add Path", "zh-Hans": "添加路径"],
            "dialog.edit.entry": ["en": "Edit Path", "zh-Hans": "编辑路径"],
            "dialog.add.terminal": ["en": "Add Terminal", "zh-Hans": "添加终端"],
            "menu.recent": ["en": "Recent", "zh-Hans": "最近"],
            "menu.recent.added": ["en": "Recently Added", "zh-Hans": "最近添加"],
            "menu.frequent": ["en": "Frequently Opened", "zh-Hans": "常启动"],
            "menu.no.recent": ["en": "No recent items", "zh-Hans": "暂无最近项"],
            "menu.no.frequent": ["en": "No launch history", "zh-Hans": "暂无启动记录"],
            "settings.counts": ["en": "Launch Counts", "zh-Hans": "启动计数"],
            "settings.counts.hint": [
                "en": "Terminal and herdr launches share one counter per path.",
                "zh-Hans": "终端与 herdr 启动共用同一计数。"
            ],
            "settings.counts.empty": ["en": "No launch counts yet", "zh-Hans": "暂无启动计数"],
            "settings.counts.clear.one": ["en": "Clear count", "zh-Hans": "清除该计数"],
            "settings.counts.clear.all": ["en": "Clear All Counts", "zh-Hans": "清除全部计数"],
            "settings.counts.cleared": ["en": "All launch counts cleared", "zh-Hans": "已清除全部启动计数"],
            "badge.default": ["en": "Default", "zh-Hans": "默认"],
            "badge.custom": ["en": "Custom", "zh-Hans": "自定义"],
            "workspace.contents": ["en": "Contents", "zh-Hans": "内容"],
            "workspace.scanning": ["en": "Scanning folder…", "zh-Hans": "正在扫描文件夹…"],
            "workspace.refresh": ["en": "Refresh", "zh-Hans": "刷新"],
            "workspace.empty": ["en": "This workspace folder is empty.", "zh-Hans": "该工作区目录为空。"],
            "workspace.action.add.library": [
                "en": "Add to Library",
                "zh-Hans": "加入路径库"
            ],
            "workspace.truncated": ["en": "truncated", "zh-Hans": "已截断"],
            "workspace.item.info": ["en": "Item Info", "zh-Hans": "项目信息"],
            "workspace.item.none": ["en": "Select a file or folder", "zh-Hans": "选择一个文件或文件夹"],
            "workspace.item.type": ["en": "Type", "zh-Hans": "类型"],
            "workspace.item.file": ["en": "File", "zh-Hans": "文件"],
            "workspace.item.folder": ["en": "Folder", "zh-Hans": "文件夹"],
            "workspace.item.size": ["en": "Size", "zh-Hans": "大小"],
            "workspace.item.modified": ["en": "Modified", "zh-Hans": "修改时间"],
            "workspace.item.extension": ["en": "Extension", "zh-Hans": "扩展名"],
            "workspace.item.children": ["en": "Children", "zh-Hans": "子项数"],
            "detail.repo": ["en": "Repository", "zh-Hans": "仓库信息"],
            "detail.meta": ["en": "Details", "zh-Hans": "其他信息"],
            "detail.git.repo": ["en": "Git Repository", "zh-Hans": "Git 仓库"],
            "status.remote": ["en": "Remote", "zh-Hans": "远程"],
            "status.last.commit": ["en": "Last Commit", "zh-Hans": "最近提交"],
            "status.working.tree": ["en": "Working Tree", "zh-Hans": "工作区状态"]
        ]

        let lang = resolvedLanguageCode()
        if let value = table[key]?[lang] {
            return value
        }
        return table[key]?["en"] ?? key
    }

    private func resolvedLanguageCode() -> String {
        switch language {
        case .english:
            return "en"
        case .chinese:
            return "zh-Hans"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            if preferred.hasPrefix("zh") { return "zh-Hans" }
            return "en"
        }
    }
}
