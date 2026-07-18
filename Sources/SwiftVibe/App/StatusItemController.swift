import AppKit

/// Native menu-bar status item with system menu anchoring.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    static let shared = StatusItemController()

    /// Stable autosave key so macOS remembers preferred menu-bar position.
    private static let autosaveName = "SwiftVibe.StatusItem"

    private var statusItem: NSStatusItem?
    private weak var store: AppStore?
    private let menu = NSMenu()

    private override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    func install(store: AppStore) {
        self.store = store

        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

            // Let the system persist/restore the preferred slot in the menu bar.
            item.autosaveName = Self.autosaveName

            if let button = item.button {
                let image = NSImage(
                    systemSymbolName: "sparkles.rectangle.stack.fill",
                    accessibilityDescription: "SwiftVibe"
                )
                image?.isTemplate = true
                // Consistent size for menu bar.
                image?.size = NSSize(width: 18, height: 18)
                button.image = image
                button.imagePosition = .imageOnly
                button.toolTip = "SwiftVibe"
                button.setButtonType(.momentaryLight)
            }

            // System attaches menu under this status item (correct anchor).
            item.menu = menu
            statusItem = item
        }

        setVisible(store.data.settings.showMenuBarIcon)
    }

    func setVisible(_ visible: Bool) {
        // Prefer isVisible when available; recreate if needed.
        if let item = statusItem {
            item.isVisible = visible
            if visible, item.menu == nil {
                item.menu = menu
            }
        }
    }

    // Rebuild only when the menu is about to open.
    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        guard let store else { return }
        let L = store.localization
        menu.removeAllItems()

        addAction(L.text("action.show.window"), #selector(showMainWindowAction))
        menu.addItem(.separator())

        addHeader(L.text("menu.recent.added"))
        let recent = store.recentlyAddedEntries
        if recent.isEmpty {
            addDisabled(L.text("menu.no.recent"))
        } else {
            for entry in recent {
                addEntry(entry, showCount: false)
            }
        }

        menu.addItem(.separator())

        addHeader(L.text("menu.frequent"))
        let frequent = store.frequentLaunchEntries
        if frequent.isEmpty {
            addDisabled(L.text("menu.no.frequent"))
        } else {
            for entry in frequent {
                addEntry(entry, showCount: true)
            }
        }

        menu.addItem(.separator())
        addAction(L.text("action.quit"), #selector(quitAction), key: "q")
    }

    private func addHeader(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func addDisabled(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func addAction(_ title: String, _ action: Selector, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = true
        menu.addItem(item)
    }

    private func addEntry(_ entry: PathEntry, showCount: Bool) {
        let title = showCount
            ? "\(entry.name)  (\(entry.launchCount))"
            : entry.name

        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = true
        let sub = NSMenu()
        sub.autoenablesItems = false

        let terminal = NSMenuItem(
            title: store?.localization.text("action.open.terminal") ?? "Terminal",
            action: #selector(openTerminalAction(_:)),
            keyEquivalent: ""
        )
        terminal.target = self
        terminal.representedObject = entry.id.uuidString
        terminal.isEnabled = !entry.path.isEmpty
        sub.addItem(terminal)

        if store?.isHerdrActive == true {
            let herdr = NSMenuItem(
                title: store?.localization.text("action.open.herdr") ?? "herdr",
                action: #selector(openHerdrAction(_:)),
                keyEquivalent: ""
            )
            herdr.target = self
            herdr.representedObject = entry.id.uuidString
            herdr.isEnabled = !entry.path.isEmpty
            sub.addItem(herdr)
        }

        let finder = NSMenuItem(
            title: store?.localization.text("action.open.finder") ?? "Finder",
            action: #selector(openFinderAction(_:)),
            keyEquivalent: ""
        )
        finder.target = self
        finder.representedObject = entry.id.uuidString
        finder.isEnabled = !entry.path.isEmpty
        sub.addItem(finder)

        item.submenu = sub
        menu.addItem(item)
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
