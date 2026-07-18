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
            setVisible(store.data.settings.showMenuBarIcon)
            return
        }
        didInstall = true

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "sparkles.rectangle.stack.fill",
                accessibilityDescription: "SwiftVibe"
            )
            image?.isTemplate = true
            image?.size = NSSize(width: 18, height: 18)
            button.image = image
            button.imagePosition = .imageOnly
            button.toolTip = "SwiftVibe"
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
        setVisible(store.data.settings.showMenuBarIcon)
    }

    func setVisible(_ visible: Bool) {
        statusItem?.isVisible = visible
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        guard let store else { return }
        let L = store.localization
        menu.removeAllItems()

        add(menu, L.text("action.show.window"), #selector(showMainWindowAction))
        menu.addItem(.separator())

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

    /// Submenu: Terminal / herdr / Finder.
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

        return sub
    }

    private func optionItem(
        title: String,
        action: Selector,
        entryID: String,
        enabled: Bool,
        emphasized: Bool
    ) -> NSMenuItem {
        // Use a Unicode star in the title — SF Symbol menu images are easy to miss / not render.
        let displayTitle = emphasized ? "★  \(title)" : "     \(title)"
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

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
