import AppKit

/// Pure AppKit status item + native hierarchical NSMenu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    static let shared = StatusItemController()

    private var statusItem: NSStatusItem?
    private weak var store: AppStore?
    private var didInstall = false

    private override init() {
        super.init()
    }

    func install(store: AppStore) {
        self.store = store
        guard !didInstall else {
            applyIconAppearance()
            setVisible(store.data.settings.showMenuBarIcon)
            return
        }
        didInstall = true

        // Fixed width (not variableLength) keeps the icon centered in the menu bar.
        let item = NSStatusBar.system.statusItem(withLength: 22)
        statusItem = item
        applyIconAppearance()

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        setVisible(store.data.settings.showMenuBarIcon)
    }

    func setVisible(_ visible: Bool) {
        statusItem?.isVisible = visible
        // Re-assert layout after visibility toggles.
        if visible {
            statusItem?.length = 22
            applyIconAppearance()
        }
    }

    private func applyIconAppearance() {
        guard let button = statusItem?.button else { return }
        statusItem?.length = 22
        let image = NSImage(
            systemSymbolName: "sparkles.rectangle.stack.fill",
            accessibilityDescription: "WeaveDeck"
        )
        image?.isTemplate = true
        image?.size = NSSize(width: 16, height: 16)
        // Never leave a title — it expands the item and looks skewed.
        button.title = ""
        button.image = image
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.imageHugsTitle = true
        button.appearsDisabled = false
        button.setButtonType(.momentaryLight)
        updateHerdrTooltip()
    }

    /// Tooltip only — never write into button.title (that skews the menu bar icon).
    func updateHerdrTooltip() {
        guard let button = statusItem?.button else { return }
        // Keep icon layout stable every time tooltip updates.
        if button.title != "" {
            button.title = ""
            button.imagePosition = .imageOnly
        }
        guard let store, store.isHerdrActive else {
            button.toolTip = "WeaveDeck"
            return
        }
        let cache = store.herdrSessionCache
        if cache.anyRunning {
            let names = cache.runningSessions.map(\.name)
            if names.isEmpty {
                button.toolTip = "WeaveDeck - herdr running"
            } else {
                button.toolTip = "WeaveDeck - herdr: \(names.joined(separator: ", "))"
            }
        } else {
            button.toolTip = "WeaveDeck - herdr idle"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // Cache only — never kick CLI here (causes beachball on menu open).
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        guard let store else { return }
        let L = store.localization
        menu.removeAllItems()

        add(menu, L.text("action.show.window"), #selector(showMainWindowAction))
        menu.addItem(.separator())

        if store.isHerdrActive {
            addHerdrControlSection(menu)
            menu.addItem(.separator())
        }

        if !store.favoriteEntries.isEmpty {
            addHeader(menu, L.text("nav.favorites"))
            store.favoriteEntries.forEach { addEntry(menu, $0, showCount: false) }
            menu.addItem(.separator())
        }

        addHeader(menu, L.text("menu.recent.added"))
        let recent = store.recentlyAddedEntries
        if recent.isEmpty {
            addDisabled(menu, L.text("menu.no.recent"))
        } else {
            recent.forEach { addEntry(menu, $0, showCount: false) }
        }

        menu.addItem(.separator())

        addHeader(menu, L.text("menu.frequent"))
        let frequent = store.frequentLaunchEntries
        if frequent.isEmpty {
            addDisabled(menu, L.text("menu.no.frequent"))
        } else {
            frequent.forEach { addEntry(menu, $0, showCount: true) }
        }

        menu.addItem(.separator())
        add(menu, L.text("action.quit"), #selector(quitAction), key: "q")
    }

    /// Top-level herdr controls. Reads cache only — no CLI (menu open stays instant).
    private func addHerdrControlSection(_ menu: NSMenu) {
        guard let store else { return }
        let L = store.localization
        let cache = store.herdrSessionCache
        let running = cache.runningSessions
        let anyRunning = cache.anyRunning

        addHeader(menu, L.text("menu.herdr"))

        if anyRunning {
            if running.isEmpty {
                addDisabled(menu, "[\(L.text("herdr.session.running"))]")
            } else if running.count == 1, let only = running.first {
                let label = only.isDefault
                    ? "[\(L.text("herdr.session.running"))] \(L.text("herdr.session.default"))"
                    : "[\(L.text("herdr.session.running"))] \(only.name)"
                addDisabled(menu, label)
            } else {
                addDisabled(
                    menu,
                    "[\(L.text("herdr.session.running.count").replacingOccurrences(of: "{n}", with: "\(running.count)"))]"
                )
            }
        } else {
            addDisabled(menu, "[\(L.text("herdr.session.idle"))]")
        }

        if anyRunning {
            if running.count <= 1 {
                let focus = NSMenuItem(
                    title: L.text("herdr.session.focus"),
                    action: #selector(focusHerdrSessionAction(_:)),
                    keyEquivalent: ""
                )
                focus.target = self
                focus.representedObject = running.first?.name
                focus.isEnabled = true
                menu.addItem(focus)

                let stop = NSMenuItem(
                    title: L.text("herdr.session.stop"),
                    action: #selector(stopHerdrSessionAction(_:)),
                    keyEquivalent: ""
                )
                stop.target = self
                stop.representedObject = running.first?.name
                stop.isEnabled = true
                menu.addItem(stop)
            } else {
                let focusRoot = NSMenuItem(
                    title: L.text("herdr.session.focus"),
                    action: nil,
                    keyEquivalent: ""
                )
                focusRoot.isEnabled = true
                let focusSub = NSMenu()
                focusSub.autoenablesItems = false
                for session in running {
                    let title = session.isDefault
                        ? "\(session.name) (\(L.text("herdr.session.default")))"
                        : session.name
                    let item = NSMenuItem(
                        title: title,
                        action: #selector(focusHerdrSessionAction(_:)),
                        keyEquivalent: ""
                    )
                    item.target = self
                    item.representedObject = session.name
                    item.isEnabled = true
                    focusSub.addItem(item)
                }
                focusRoot.submenu = focusSub
                menu.addItem(focusRoot)

                let stopRoot = NSMenuItem(
                    title: L.text("herdr.session.stop"),
                    action: nil,
                    keyEquivalent: ""
                )
                stopRoot.isEnabled = true
                let stopSub = NSMenu()
                stopSub.autoenablesItems = false
                for session in running {
                    let title = session.isDefault
                        ? "\(session.name) (\(L.text("herdr.session.default")))"
                        : session.name
                    let item = NSMenuItem(
                        title: title,
                        action: #selector(stopHerdrSessionAction(_:)),
                        keyEquivalent: ""
                    )
                    item.target = self
                    item.representedObject = session.name
                    item.isEnabled = true
                    stopSub.addItem(item)
                }
                stopRoot.submenu = stopSub
                menu.addItem(stopRoot)
            }
        } else {
            add(menu, L.text("herdr.session.start"), #selector(startHerdrSessionAction))
            let focus = NSMenuItem(
                title: L.text("herdr.session.focus"),
                action: #selector(focusHerdrDefaultAction),
                keyEquivalent: ""
            )
            focus.target = self
            focus.isEnabled = false
            menu.addItem(focus)
            let stop = NSMenuItem(
                title: L.text("herdr.session.stop"),
                action: #selector(stopHerdrDefaultAction),
                keyEquivalent: ""
            )
            stop.target = self
            stop.isEnabled = false
            menu.addItem(stop)
        }
    }

    private func addHeader(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func addDisabled(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = true
        menu.addItem(item)
    }

    private func addEntry(_ menu: NSMenu, _ entry: PathEntry, showCount: Bool) {
        let title = showCount ? "\(entry.name)  (\(entry.launchCount))" : entry.name
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = !entry.path.isEmpty
        item.representedObject = entry.id.uuidString
        item.submenu = makeSubmenu(for: entry)
        menu.addItem(item)
    }

    /// Submenu: Terminal / herdr / Editors / Finder.
    /// Preferred action is listed first and marked with a star icon.
    private func makeSubmenu(for entry: PathEntry) -> NSMenu {
        let sub = NSMenu()
        sub.autoenablesItems = false
        let L = store?.localization
        let preferred = resolvedClickAction()
        let id = entry.id.uuidString
        let enabled = !entry.path.isEmpty

        var actions: [(MenuBarClickAction, String, Selector)] = [
            (.terminal, L?.text("action.open.terminal") ?? "Terminal", #selector(openTerminalAction(_:))),
            (.finder, L?.text("action.open.finder") ?? "Finder", #selector(openFinderAction(_:)))
        ]
        if store?.isHerdrActive == true {
            actions.insert(
                (.herdr, L?.text("action.open.herdr") ?? "herdr", #selector(openHerdrAction(_:))),
                at: 1
            )
        }

        // Preferred first for least thinking; star icon emphasizes it.
        actions.sort { a, b in
            if a.0 == preferred { return true }
            if b.0 == preferred { return false }
            return false
        }

        for (kind, title, sel) in actions {
            sub.addItem(
                optionItem(
                    title: title,
                    action: sel,
                    entryID: id,
                    enabled: enabled,
                    emphasized: kind == preferred
                )
            )
        }

        // Editors: single item or nested submenu (not part of click-default enum).
        let editors = store?.availableEditors ?? []
        if editors.count == 1, let only = editors.first {
            let title = "\(L?.text("action.open.editor.named") ?? "Open in") \(only.name)"
            let item = NSMenuItem(title: title, action: #selector(openEditorAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ["entry": id, "editor": only.id.uuidString]
            item.isEnabled = enabled
            // Insert before Finder (last action).
            let finderIndex = sub.items.lastIndex { $0.action == #selector(openFinderAction(_:)) } ?? sub.items.count
            sub.insertItem(item, at: finderIndex)
        } else if editors.count > 1 {
            let root = NSMenuItem(
                title: L?.text("action.open.editor") ?? "Open in Editor",
                action: nil,
                keyEquivalent: ""
            )
            root.isEnabled = enabled
            let editorMenu = NSMenu()
            editorMenu.autoenablesItems = false
            for editor in editors {
                let item = NSMenuItem(
                    title: editor.name,
                    action: #selector(openEditorAction(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = ["entry": id, "editor": editor.id.uuidString]
                item.isEnabled = enabled
                editorMenu.addItem(item)
            }
            root.submenu = editorMenu
            let finderIndex = sub.items.lastIndex { $0.action == #selector(openFinderAction(_:)) } ?? sub.items.count
            sub.insertItem(root, at: finderIndex)
        }

        return sub
    }

    private func optionItem(
        title: String,
        action: Selector,
        entryID: String,
        enabled: Bool,
        emphasized: Bool
    ) -> NSMenuItem {
        // Star prefix only on default — no leading spaces (they make the menu look skewed).
        let displayTitle = emphasized ? "★ \(title)" : title
        let item = NSMenuItem(title: displayTitle, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = entryID
        item.isEnabled = enabled
        return item
    }

    private func resolvedClickAction() -> MenuBarClickAction {
        guard let store else { return .terminal }
        var action = store.data.settings.menuBarClickAction
        if action == .herdr, !store.isHerdrActive {
            action = .terminal
        }
        return action
    }

    private func entry(from sender: NSMenuItem) -> PathEntry? {
        guard
            let store,
            let idString = sender.representedObject as? String,
            let id = UUID(uuidString: idString)
        else { return nil }
        return store.data.entries.first { $0.id == id }
    }

    @objc private func showMainWindowAction() {
        WindowManager.showMainWindow()
    }

    @objc private func startHerdrSessionAction() {
        store?.startHerdrSession()
    }

    @objc private func focusHerdrDefaultAction() {
        // Capture name before menu tears down; focus itself delays for activation.
        store?.focusHerdrSession(name: nil)
    }

    @objc private func stopHerdrDefaultAction() {
        store?.stopHerdrSession(name: nil)
    }

    @objc private func focusHerdrSessionAction(_ sender: NSMenuItem) {
        // Copy string — representedObject may not survive menu dismissal.
        let name = (sender.representedObject as? String).map { String($0) }
        store?.focusHerdrSession(name: name)
    }

    @objc private func stopHerdrSessionAction(_ sender: NSMenuItem) {
        let name = sender.representedObject as? String
        store?.stopHerdrSession(name: name)
    }

    @objc private func openTerminalAction(_ sender: NSMenuItem) {
        guard let entry = entry(from: sender) else { return }
        store?.openEntry(entry)
    }

    @objc private func openHerdrAction(_ sender: NSMenuItem) {
        guard let entry = entry(from: sender) else { return }
        store?.openInHerdr(entry)
    }

    @objc private func openFinderAction(_ sender: NSMenuItem) {
        guard let entry = entry(from: sender) else { return }
        store?.openInFinder(entry)
    }

    @objc private func openEditorAction(_ sender: NSMenuItem) {
        guard
            let store,
            let info = sender.representedObject as? [String: String],
            let entryID = info["entry"].flatMap(UUID.init(uuidString:)),
            let editorID = info["editor"].flatMap(UUID.init(uuidString:)),
            let entry = store.data.entries.first(where: { $0.id == entryID }),
            let editor = store.data.settings.editors.first(where: { $0.id == editorID })
        else { return }
        store.openInEditor(entry, editor: editor)
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
