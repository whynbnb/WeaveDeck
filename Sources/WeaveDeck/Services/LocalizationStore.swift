import Foundation
import SwiftUI

@MainActor
final class LocalizationStore: ObservableObject {
    @Published var language: AppLanguage = .system

    func text(_ key: String) -> String {
        let table: [String: [String: String]] = [
            "app.name": ["en": "WeaveDeck", "zh-Hans": "WeaveDeck"],
            "app.subtitle": [
                "en": "Path Manager",
                "zh-Hans": "路径管理"
            ],
            "about.menu": ["en": "About WeaveDeck", "zh-Hans": "关于 WeaveDeck"],
            "about.version": ["en": "Version {v}", "zh-Hans": "版本 {v}"],
            "about.tagline": [
                "en": "Path manager for local Git projects, made with SwiftUI.",
                "zh-Hans": "用 SwiftUI 构建的本地 Git 项目管理器。"
            ],
            "about.license": ["en": "MIT License", "zh-Hans": "MIT 开源许可"],
            "about.credit": [
                "en": "Vibe Coding而成（DeepSeek V4.1 Flash 1017 / OpenCode）",
                "zh-Hans": "Vibe Coding而成（DeepSeek V4.1 Flash 1017 / OpenCode）"
            ],
            "about.copyright": [
                "en": "Copyright © 2026 0x574859",
                "zh-Hans": "版权所有 © 2026 0x574859"
            ],
            "nav.library": ["en": "Library", "zh-Hans": "库"],
            "nav.favorites": ["en": "Favorites", "zh-Hans": "收藏"],
            "nav.git": ["en": "Git", "zh-Hans": "Git"],
            "nav.views": ["en": "Views", "zh-Hans": "视图"],
            "nav.workspaces": ["en": "Workspaces", "zh-Hans": "工作区"],
            "nav.directories": ["en": "Directories", "zh-Hans": "目录"],
            "search.placeholder": ["en": "Search", "zh-Hans": "搜索"],
            "nav.settings": ["en": "Settings", "zh-Hans": "设置"],
            "git.page.title": ["en": "Git", "zh-Hans": "Git 管理"],
            "git.page.empty": [
                "en": "No paths match this filter.",
                "zh-Hans": "没有符合筛选的路径。"
            ],
            "git.page.help.title": ["en": "About Git view", "zh-Hans": "关于 Git 视图"],
            "git.page.help.body": [
                "en": "Local status comes from git on disk. GitHub is tracked via origin only (manual refresh). Gitea/Forgejo can sync remote metadata via API when a matching host + token is configured.",
                "zh-Hans": "本地状态来自磁盘上的 git。GitHub 仅通过 origin 追踪（手动刷新）。Gitea/Forgejo 在配置了匹配主机与 Token 后可用 API 同步远端元数据。"
            ],
            "git.page.help.hosts": [
                "en": "Configured hosts:",
                "zh-Hans": "已配置主机："
            ],
            "git.page.help.no.hosts": [
                "en": "No Gitea/Forgejo hosts — add them in Settings → Git Hosts for API sync.",
                "zh-Hans": "尚未配置 Gitea/Forgejo — 请在 设置 → Git 主机 添加以使用 API 同步。"
            ],
            "git.filter.all": ["en": "All paths", "zh-Hans": "全部路径"],
            "git.filter.repos": ["en": "Git repos", "zh-Hans": "Git 仓库"],
            "git.filter.dirty": ["en": "Dirty", "zh-Hans": "有改动"],
            "git.filter.github": ["en": "GitHub", "zh-Hans": "GitHub"],
            "git.filter.gitea": ["en": "Gitea/Forgejo", "zh-Hans": "Gitea/Forgejo"],
            "git.filter.noremote": ["en": "No origin", "zh-Hans": "无 origin"],
            "git.provider.none": ["en": "Local", "zh-Hans": "本地"],
            "git.provider.github": ["en": "GitHub", "zh-Hans": "GitHub"],
            "git.provider.gitea": ["en": "Gitea", "zh-Hans": "Gitea"],
            "git.provider.forgejo": ["en": "Forgejo", "zh-Hans": "Forgejo"],
            "git.provider.other": ["en": "Remote", "zh-Hans": "远程"],
            "git.provider.hosts": ["en": "Gitea host", "zh-Hans": "可建库"],
            "git.card.can.create": [
                "en": "You can still create a Gitea/Forgejo repo for this path.",
                "zh-Hans": "仍可在 Gitea/Forgejo 上为该路径创建仓库。"
            ],
            "git.card.hosts.available": [
                "en": "Gitea/Forgejo hosts ready — create or sync in parallel with origin.",
                "zh-Hans": "已配置 Gitea/Forgejo，可与 origin（如 GitHub）并行建库/同步。"
            ],
            "git.action.refresh.local": ["en": "Refresh local", "zh-Hans": "刷新本地"],
            "git.action.sync.api": ["en": "Sync remotes", "zh-Hans": "同步远端"],
            "git.action.sync.api.hint": [
                "en": "Local git for all; API only for Gitea/Forgejo hosts with tokens.",
                "zh-Hans": "全部刷新本地 git；仅对已配置 Token 的 Gitea/Forgejo 调 API。"
            ],
            "git.action.sync.one": ["en": "Sync API", "zh-Hans": "同步 API"],
            "git.action.open.library": ["en": "Open in Library", "zh-Hans": "在库中打开"],
            "git.action.open.web": ["en": "Open in browser", "zh-Hans": "浏览器打开"],
            "git.action.push.remote": ["en": "Push to remote", "zh-Hans": "推送到远端"],
            "push.console.running": ["en": "Running…", "zh-Hans": "执行中…"],
            "push.console.copy": ["en": "Copy log", "zh-Hans": "复制日志"],
            "push.console.copied": ["en": "Copied", "zh-Hans": "已复制"],
            "push.console.close": ["en": "Close", "zh-Hans": "关闭"],
            "git.sync.done": ["en": "Git sync finished", "zh-Hans": "Git 同步完成"],
            "git.card.not.repo": ["en": "Not a Git repository", "zh-Hans": "非 Git 仓库"],
            "git.card.no.origin": ["en": "No origin", "zh-Hans": "无 origin"],
            "git.card.github.manual": [
                "en": "GitHub: status from local git only. Auto sync later.",
                "zh-Hans": "GitHub：仅本地 git 状态。自动同步以后再加。"
            ],
            "git.card.api": ["en": "Remote API", "zh-Hans": "远端 API"],
            "git.card.api.idle": [
                "en": "Not synced yet — use Sync API.",
                "zh-Hans": "尚未同步 — 点「同步 API」。"
            ],
            "git.card.syncing": ["en": "Syncing…", "zh-Hans": "同步中…"],
            "git.card.remote.name": ["en": "Remote", "zh-Hans": "远端"],
            "git.card.remote.branch": ["en": "Default branch", "zh-Hans": "默认分支"],
            "git.card.visibility": ["en": "Visibility", "zh-Hans": "可见性"],
            "git.card.public": ["en": "Public", "zh-Hans": "公开"],
            "git.card.remote.empty": ["en": "Remote repo is empty", "zh-Hans": "远端仓库为空"],
            "git.card.local.sync": ["en": "Local", "zh-Hans": "本地"],
            "git.card.api.sync": ["en": "API", "zh-Hans": "API"],
            "git.api.no.host": [
                "en": "Origin host not in Settings → Git Hosts",
                "zh-Hans": "origin 主机未在 设置 → Git 主机 中配置"
            ],
            "filter.advanced": ["en": "Filter", "zh-Hans": "筛选"],
            "filter.clear": ["en": "Clear Filters", "zh-Hans": "清除筛选"],
            "filter.reset": ["en": "Reset", "zh-Hans": "重置"],
            "filter.favorite.only": ["en": "Favorites only", "zh-Hans": "仅收藏"],
            "filter.tags": ["en": "Custom tags (any)", "zh-Hans": "自定义标签（任一）"],
            "filter.tags.empty": ["en": "No custom tags", "zh-Hans": "暂无自定义标签"],
            "filter.tags.empty.hint": [
                "en": "Add tags while editing a project",
                "zh-Hans": "可在编辑项目时添加标签"
            ],
            "filter.remote": ["en": "Remote", "zh-Hans": "远端"],
            "filter.remote.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.remote.has": ["en": "Has remote", "zh-Hans": "有远端"],
            "filter.remote.none": ["en": "No remote", "zh-Hans": "无远端"],
            "filter.worktree": ["en": "Working tree", "zh-Hans": "工作区"],
            "filter.worktree.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.worktree.dirty": ["en": "Dirty", "zh-Hans": "有改动"],
            "filter.worktree.clean": ["en": "Clean", "zh-Hans": "干净"],
            "filter.path": ["en": "Path", "zh-Hans": "路径"],
            "filter.path.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.path.exists": ["en": "Exists", "zh-Hans": "存在"],
            "filter.path.missing": ["en": "Missing", "zh-Hans": "缺失"],
            "filter.gittags": ["en": "Git tags", "zh-Hans": "Git 标签"],
            "filter.gittags.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.gittags.has": ["en": "Has tags", "zh-Hans": "有标签"],
            "filter.gittags.none": ["en": "No tags", "zh-Hans": "无标签"],
            "filter.provider": ["en": "Git source", "zh-Hans": "Git 来源"],
            "filter.provider.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.provider.github": ["en": "GitHub", "zh-Hans": "GitHub"],
            "filter.provider.gitea": ["en": "Gitea", "zh-Hans": "Gitea"],
            "filter.provider.local": ["en": "Local", "zh-Hans": "本地"],
            "filter.provider.other": ["en": "Other", "zh-Hans": "其他"],
            "filter.recent": ["en": "Last used", "zh-Hans": "最近使用"],
            "filter.recent.any": ["en": "Any", "zh-Hans": "全部"],
            "filter.recent.week": ["en": "7 days", "zh-Hans": "7 天内"],
            "filter.recent.month": ["en": "30 days", "zh-Hans": "30 天内"],
            "filter.recent.never": ["en": "Never", "zh-Hans": "从未打开"],
            "filter.sort.title": ["en": "Sort", "zh-Hans": "排序"],
            "filter.sort.ascending": ["en": "Ascending", "zh-Hans": "升序"],
            "filter.sort.ascending.hint": [
                "en": "Off: newest first / Z→A",
                "zh-Hans": "关闭时：最新优先 / 名称倒序"
            ],
            "filter.sort.name": ["en": "Name", "zh-Hans": "名称"],
            "filter.sort.tagdate": ["en": "Tag time", "zh-Hans": "标签时间"],
            "filter.sort.repocreated": ["en": "Repo created", "zh-Hans": "仓库创建时间"],
            "filter.sort.lastcommit": ["en": "Last commit", "zh-Hans": "最后提交时间"],
            "filter.sort.git.loading.hint": [
                "en": "Reading git dates…",
                "zh-Hans": "正在读取 Git 时间…"
            ],
            "filter.done": ["en": "Done", "zh-Hans": "完成"],
            "filter.results": ["en": "projects", "zh-Hans": "个项目"],
            "group.1d": ["en": "Last 1 day", "zh-Hans": "1 天内"],
            "group.7d": ["en": "Last 7 days", "zh-Hans": "7 天内"],
            "group.30d": ["en": "Last 30 days", "zh-Hans": "30 天内"],
            "group.older": ["en": "Older", "zh-Hans": "更早"],
            "group.none": ["en": "No date", "zh-Hans": "无时间"],
            "row.commits.since.tag": [
                "en": "{n} commits since {tag}",
                "zh-Hans": "距 {tag} 已有 {n} 个提交"
            ],
            "row.worktree.clean": ["en": "Clean", "zh-Hans": "干净"],
            "row.worktree.dirty": ["en": "{n} changes", "zh-Hans": "{n} 处改动"],
            "filter.git.loading": [
                "en": "Reading git info…",
                "zh-Hans": "正在读取 Git 信息…"
            ],
            "filter.refresh": [
                "en": "Refresh git info",
                "zh-Hans": "刷新 Git 信息"
            ],
            "filter.refresh.done": [
                "en": "Git info refreshed",
                "zh-Hans": "Git 信息已刷新"
            ],
            "empty.filtered": [
                "en": "No projects match the current filters.",
                "zh-Hans": "没有符合当前筛选条件的项目。"
            ],
            "tags.empty": ["en": "No tags yet", "zh-Hans": "暂无标签"],
            "tags.placeholder": ["en": "New tag", "zh-Hans": "新标签"],
            "tags.add": ["en": "Add Tag", "zh-Hans": "添加标签"],
            "action.add": ["en": "Add", "zh-Hans": "添加"],
            "action.add.project": ["en": "Add Project", "zh-Hans": "添加项目"],
            "action.add.directory": ["en": "Add Directory…", "zh-Hans": "添加目录…"],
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
            "action.create": ["en": "Create", "zh-Hans": "创建"],
            "action.cancel": ["en": "Cancel", "zh-Hans": "取消"],
            "action.add.to.group": ["en": "Add to Workspace", "zh-Hans": "加入工作区"],
            "action.remove.from.group": ["en": "Remove from Workspace", "zh-Hans": "移出工作区"],
            "group.new": ["en": "New Workspace…", "zh-Hans": "新建工作区…"],
            "group.new.title": ["en": "New Workspace", "zh-Hans": "新建工作区"],
            "group.rename": ["en": "Rename…", "zh-Hans": "重命名…"],
            "group.rename.title": ["en": "Rename Workspace", "zh-Hans": "重命名工作区"],
            "group.delete": ["en": "Delete Workspace", "zh-Hans": "删除工作区"],
            "group.name": ["en": "Workspace name", "zh-Hans": "工作区名称"],
            "scan.title.new": ["en": "Add Directory", "zh-Hans": "添加目录"],
            "scan.title.existing": ["en": "Scan Directory", "zh-Hans": "扫描目录"],
            "scan.name": ["en": "Name", "zh-Hans": "名称"],
            "scan.name.placeholder": ["en": "Directory name", "zh-Hans": "目录名称"],
            "scan.root": ["en": "Directory", "zh-Hans": "扫描目录"],
            "scan.root.placeholder": ["en": "Choose or type a directory", "zh-Hans": "选择或输入目录"],
            "scan.choose": ["en": "Choose…", "zh-Hans": "选择…"],
            "scan.depth": ["en": "Depth", "zh-Hans": "递归深度"],
            "scan.depth.hint": ["en": "1 = direct subfolders only", "zh-Hans": "1 = 仅直接子目录"],
            "scan.exclude": ["en": "Excluded folders", "zh-Hans": "排除目录"],
            "scan.exclude.hint": [
                "en": "Comma-separated folder names, e.g. node_modules, build, vendor",
                "zh-Hans": "用逗号分隔目录名，例如 node_modules、build、vendor"
            ],
            "scan.run": ["en": "Scan", "zh-Hans": "扫描"],
            "scan.scanning": ["en": "Scanning…", "zh-Hans": "正在扫描…"],
            "scan.found": ["en": "{n} repositories found", "zh-Hans": "发现 {n} 个 Git 仓库"],
            "scan.selected": ["en": "{n} selected", "zh-Hans": "已选 {n} 个"],
            "scan.select.all": ["en": "Select All", "zh-Hans": "全选"],
            "scan.select.none": ["en": "Clear", "zh-Hans": "全不选"],
            "scan.empty": [
                "en": "No git repositories found. Try increasing the depth or check the excluded folders.",
                "zh-Hans": "未发现 Git 仓库。试试增加递归深度或检查排除目录。"
            ],
            "scan.needs.path": [
                "en": "Choose a directory to scan.",
                "zh-Hans": "请选择要扫描的目录。"
            ],
            "scan.save": ["en": "Save", "zh-Hans": "保存"],
            "scan.already": ["en": "Added", "zh-Hans": "已添加"],
            "scan.save.and.add": [
                "en": "Save & Add {n}",
                "zh-Hans": "保存并添加 {n} 个"
            ],
            "scan.folder.saved": [
                "en": "Directory saved for later scanning",
                "zh-Hans": "目录已保存，之后可继续扫描"
            ],
            "scan.invalid.folder": [
                "en": "Choose an existing directory",
                "zh-Hans": "请选择已存在的目录"
            ],
            "scan.rescan": ["en": "Rescan…", "zh-Hans": "重新扫描…"],
            "scan.remove": ["en": "Remove Directory", "zh-Hans": "移除目录"],
            "scan.excluded": ["en": "Excluded", "zh-Hans": "已排除"],
            "scan.excluded.count": [
                "en": "Excluded {n} project(s)",
                "zh-Hans": "已排除 {n} 个项目"
            ],
            "scan.pruned.count": [
                "en": "Removed {n} moved project(s)",
                "zh-Hans": "已清理 {n} 个已移走的项目"
            ],
            "scan.excluded.one": [
                "en": "Excluded from this directory — it won't be re-added on rescan",
                "zh-Hans": "已从此目录排除，重新扫描不会再添加"
            ],
            "action.exclude.from.folder": [
                "en": "Exclude from Directory",
                "zh-Hans": "从此目录排除"
            ],
            "scan.exclude.projects.hint": [
                "en": "Uncheck a project to exclude it from the library; a rescan won't add it back.",
                "zh-Hans": "取消勾选即从库中排除该项目，重新扫描不会再添加。"
            ],
            "scan.switch": [
                "en": "Add as directory…",
                "zh-Hans": "改用「添加目录」…"
            ],
            "action.choose.folder": ["en": "Choose Folder", "zh-Hans": "选择文件夹"],
            "action.show.window": ["en": "Show Main Window", "zh-Hans": "显示主窗口"],
            "action.quit": ["en": "Quit", "zh-Hans": "退出"],
            "empty.entries": [
                "en": "No projects yet. Add a project or a directory to get started.",
                "zh-Hans": "还没有项目。添加项目或目录开始使用。"
            ],
            "drop.hint": [
                "en": "Drop a git repository or a folder containing them",
                "zh-Hans": "拖入 Git 仓库或包含仓库的目录"
            ],
            "drop.invalid": [
                "en": "Please drop a folder",
                "zh-Hans": "请拖入文件夹"
            ],
            "drop.duplicate": [
                "en": "This path is already added",
                "zh-Hans": "该路径已添加"
            ],
            "drop.not.git": [
                "en": "Only git repositories can be added",
                "zh-Hans": "仅支持添加 Git 仓库"
            ],
            "drop.added": [
                "en": "Added {n}",
                "zh-Hans": "已添加 {n} 个"
            ],
            "empty.favorites": [
                "en": "No favorites yet. Star a path to pin it here.",
                "zh-Hans": "还没有收藏。给路径点星即可置顶到这里。"
            ],
            "empty.group": [
                "en": "This workspace has no paths yet. Drag entries here from the list, or add new ones while it is selected.",
                "zh-Hans": "这个工作区还没有路径。把列表里的条目拖到侧栏工作区，或在选中它时添加新路径。"
            ],
            "empty.folder": [
                "en": "No projects from this directory yet. Click the rescan button to add newly found repositories.",
                "zh-Hans": "这个目录还没有已添加的项目。点顶部的重新扫描按钮添加新发现的仓库。"
            ],
            "action.favorite": ["en": "Favorite", "zh-Hans": "收藏"],
            "action.unfavorite": ["en": "Unfavorite", "zh-Hans": "取消收藏"],
            "field.name": ["en": "Name", "zh-Hans": "名称"],
            "field.path": ["en": "Path", "zh-Hans": "路径"],
            "field.notes": ["en": "Notes", "zh-Hans": "备注"],
            "field.tags": ["en": "Tags", "zh-Hans": "标签"],
            "field.include.git.page": [
                "en": "Show on Git page",
                "zh-Hans": "显示在 Git 页"
            ],
            "field.include.git.page.hint": [
                "en": "Turn off to keep this repository off the Git board.",
                "zh-Hans": "关闭后该仓库不出现在 Git 页。"
            ],
            "action.show.git.page": ["en": "Show on Git page", "zh-Hans": "显示在 Git 页"],
            "action.hide.git.page": ["en": "Hide from Git page", "zh-Hans": "从 Git 页隐藏"],
            "settings.general": ["en": "General", "zh-Hans": "通用"],
            "settings.appearance": ["en": "Appearance", "zh-Hans": "外观"],
            "settings.tab.launchers": ["en": "Launch", "zh-Hans": "启动"],
            "settings.tab.git": ["en": "Git Hosts", "zh-Hans": "Git 主机"],
            "settings.githosts": ["en": "Gitea / Forgejo", "zh-Hans": "Gitea / Forgejo"],
            "settings.githost.hint": [
                "en": "Add local or remote Gitea/Forgejo via base URL + access token. Tokens are stored under Application Support (not the system Keychain dialog).",
                "zh-Hans": "通过 Base URL + Access Token 添加本地或远端 Gitea/Forgejo。Token 保存在 Application Support（避免系统钥匙串弹窗/损坏条目）。"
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
            "githost.owner.self": ["en": "(self)", "zh-Hans": "（自己）"],
            "githost.test": ["en": "Test Connection", "zh-Hans": "测试连接"],
            "githost.test.ok": ["en": "Connected as", "zh-Hans": "已连接，用户"],
            "githost.no.token": ["en": "No token", "zh-Hans": "无 Token"],
            "githost.token.saved": ["en": "Token saved", "zh-Hans": "Token 已保存"],
            "githost.token.save.failed": [
                "en": "Failed to save token — try again",
                "zh-Hans": "Token 保存失败 — 请重试"
            ],
            "githost.error.token": [
                "en": "Access token missing — add it in Settings → Git Hosts",
                "zh-Hans": "缺少 Access Token — 请在 设置 → Git 主机 中添加"
            ],
            "githost.created": ["en": "Created repository", "zh-Hans": "已创建仓库"],
            "githost.reused": ["en": "Repository already exists", "zh-Hans": "仓库已存在"],
            "githost.creating": ["en": "Creating remote repo…", "zh-Hans": "正在创建远程仓库…"],
            "githost.create.failed": ["en": "Create failed", "zh-Hans": "创建失败"],
            "githost.exists.reuse.failed": [
                "en": "Repo exists on host but couldn't be fetched — set the remote manually.",
                "zh-Hans": "远程仓库已存在但无法读取信息，请手动设置 remote。"
            ],
            "githost.no.commits": [
                "en": "No commits yet — commit first, then push.",
                "zh-Hans": "本地还没有提交，请先 commit 再推送。"
            ],
            "action.create.remote": ["en": "Create Remote Repo", "zh-Hans": "创建远程仓库"],
            "dialog.create.remote": ["en": "Create Remote Repository", "zh-Hans": "创建远程仓库"],
            "githost.repo.name": ["en": "Repository name", "zh-Hans": "仓库名"],
            "githost.private": ["en": "Private", "zh-Hans": "私有"],
            "githost.set.origin": ["en": "Set local git remote", "zh-Hans": "设置本地 remote"],
            "githost.set.remote": ["en": "Add local git remote", "zh-Hans": "添加本地 remote"],
            "githost.remote.name": ["en": "Remote name", "zh-Hans": "Remote 名称"],
            "githost.remote.hint": [
                "en": "Default is gitea/forgejo so GitHub can keep origin.",
                "zh-Hans": "默认 gitea/forgejo，便于 GitHub 继续占用 origin。"
            ],
            "githost.remote.hint.origin": [
                "en": "origin already exists — use another name (e.g. gitea).",
                "zh-Hans": "已有 origin — 请用其它名称（如 gitea）。"
            ],
            "githost.push.after": [
                "en": "Push code after create",
                "zh-Hans": "创建后推送代码"
            ],
            "githost.push.after.hint": [
                "en": "Runs git push -u so the empty Gitea repo receives your commits.",
                "zh-Hans": "执行 git push -u，把本地提交推到新建的空仓库。"
            ],
            "githost.pushed": ["en": "pushed", "zh-Hans": "已推送"],
            "githost.push.failed": ["en": "push failed", "zh-Hans": "推送失败"],
            "githost.pushing": ["en": "Pushing…", "zh-Hans": "正在推送…"],
            "githost.push.no.link": [
                "en": "No Gitea/Forgejo remote linked — create one first.",
                "zh-Hans": "未关联 Gitea/Forgejo 远程仓库，请先创建。"
            ],
            "githost.push.no.remote": [
                "en": "Remote URL missing — refresh and retry.",
                "zh-Hans": "缺少远程地址，请刷新后重试。"
            ],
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
            "dialog.add.entry": ["en": "Add Project", "zh-Hans": "添加项目"],
            "dialog.edit.entry": ["en": "Edit Project", "zh-Hans": "编辑项目"],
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
            "detail.repo": ["en": "Repository", "zh-Hans": "仓库信息"],
            "detail.loading": ["en": "Reading repository…", "zh-Hans": "正在读取仓库…"],
            "detail.meta": ["en": "Details", "zh-Hans": "其他信息"],
            "status.remote": ["en": "Remote", "zh-Hans": "远程"],
            "status.last.commit": ["en": "Last Commit", "zh-Hans": "最近提交"],
            "status.tags": ["en": "Tags", "zh-Hans": "标签"],
            "status.clean": ["en": "Clean", "zh-Hans": "干净"],
            "status.changes": ["en": "{n} changes", "zh-Hans": "{n} 处改动"],
            "detail.tags.order": ["en": "Newest first", "zh-Hans": "按时间倒序"],
            "detail.tags.all": ["en": "All", "zh-Hans": "全部"],
            "detail.tags.all.hint": [
                "en": "Show every tag",
                "zh-Hans": "查看完整标签列表"
            ],
            "detail.usage": ["en": "Usage", "zh-Hans": "使用信息"],
            "detail.added": ["en": "Added", "zh-Hans": "添加时间"],
            "detail.last.opened": ["en": "Last opened", "zh-Hans": "最近打开"],
            "detail.never": ["en": "Never", "zh-Hans": "从未"],
            "detail.launch.count": ["en": "Launches", "zh-Hans": "启动次数"],
            "detail.git.page": ["en": "Git page", "zh-Hans": "Git 页面"],
            "detail.shown": ["en": "Shown", "zh-Hans": "显示"],
            "detail.hidden": ["en": "Hidden", "zh-Hans": "隐藏"],
            "status.working.tree": ["en": "Working Tree", "zh-Hans": "工作区状态"]
        ]

        let lang = resolvedLanguageCode()
        if let value = table[key]?[lang] {
            return value
        }
        return table[key]?["en"] ?? key
    }

    /// Locale matching the app language, so dates read in the same language as
    /// the rest of the UI rather than the system locale.
    var locale: Locale {
        switch language {
        case .english: return Locale(identifier: "en_US")
        case .chinese: return Locale(identifier: "zh_Hans_CN")
        case .system:
            // The packaged app only declares English in Info.plist, so
            // Locale.current can be en_<region> even when the user prefers
            // Chinese. Mirror the language resolution used for strings.
            if let preferred = Locale.preferredLanguages.first {
                return Locale(identifier: preferred)
            }
            return Locale.current
        }
    }

    func relativeDate(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named).locale(locale))
    }

    func fullDate(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle()
                .year().month().day()
                .hour().minute()
                .locale(locale)
        )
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
