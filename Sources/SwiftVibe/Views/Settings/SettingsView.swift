import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum SettingsTab: Hashable {
    case appearance
    case launchers
    case counts
}

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab: SettingsTab = .appearance
    @State private var showAddTerminal = false
    @State private var showAddEditor = false

    private let defaultWidth: CGFloat = 520
    private let defaultHeight: CGFloat = 560

    var body: some View {
        TabView(selection: $tab) {
            appearanceTab
                .tabItem {
                    Label(
                        store.localization.text("settings.appearance"),
                        systemImage: "paintbrush"
                    )
                }
                .tag(SettingsTab.appearance)

            launchersTab
                .tabItem {
                    Label(
                        store.localization.text("settings.tab.launchers"),
                        systemImage: "terminal"
                    )
                }
                .tag(SettingsTab.launchers)

            countsTab
                .tabItem {
                    Label(
                        store.localization.text("settings.counts"),
                        systemImage: "number"
                    )
                }
                .tag(SettingsTab.counts)
        }
        .frame(width: defaultWidth, height: defaultHeight)
        .background(
            WindowSizeFixer(
                width: defaultWidth,
                height: defaultHeight,
                minWidth: 420,
                minHeight: 420
            )
        )
        .sheet(isPresented: $showAddTerminal) {
            AddTerminalView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showAddEditor) {
            AddEditorView()
                .environmentObject(store)
        }
    }

    // MARK: - Tabs

    private var appearanceTab: some View {
        Form {
            Section {
                Picker(store.localization.text("settings.theme"), selection: themeBinding) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(store.localization.text(theme.displayKey)).tag(theme)
                    }
                }

                Picker(store.localization.text("settings.language"), selection: languageBinding) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(store.localization.text(language.displayKey)).tag(language)
                    }
                }

                Toggle(store.localization.text("settings.menubar"), isOn: menuBarBinding)

                Picker(
                    store.localization.text("settings.menubar.click"),
                    selection: menuBarClickBinding
                ) {
                    ForEach(availableClickActions) { action in
                        Text(store.localization.text(action.displayKey)).tag(action)
                    }
                }

                Text(store.localization.text("settings.menubar.click.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Stepper(
                    value: recentLimitBinding,
                    in: AppSettings.menuListMin...AppSettings.menuListMax
                ) {
                    HStack {
                        Text(store.localization.text("settings.menubar.recent.limit"))
                        Spacer()
                        Text("\(store.data.settings.recentLimit)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                Stepper(
                    value: frequentLimitBinding,
                    in: AppSettings.menuListMin...AppSettings.menuListMax
                ) {
                    HStack {
                        Text(store.localization.text("settings.menubar.frequent.limit"))
                        Spacer()
                        Text("\(store.data.settings.frequentLimit)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                Text(store.localization.text("settings.menubar.limits.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var availableClickActions: [MenuBarClickAction] {
        if store.isHerdrActive {
            return MenuBarClickAction.allCases
        }
        return MenuBarClickAction.allCases.filter { $0 != .herdr }
    }

    private var launchersTab: some View {
        Form {
            Section {
                Text(store.localization.text("settings.scan.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker(
                    store.localization.text("settings.default.terminal"),
                    selection: defaultTerminalBinding
                ) {
                    Text("Terminal (System)").tag(Optional<UUID>.none)
                    ForEach(store.data.settings.terminals) { terminal in
                        Text(terminal.name).tag(Optional(terminal.id))
                    }
                }

                HStack {
                    Button {
                        store.scanTerminals()
                    } label: {
                        if store.isScanningTerminals {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.localization.text("action.scan.terminals") + "…")
                        } else {
                            Label(
                                store.localization.text("action.scan.terminals"),
                                systemImage: "magnifyingglass"
                            )
                        }
                    }
                    .disabled(store.isScanningTerminals)

                    Button {
                        showAddTerminal = true
                    } label: {
                        Label(
                            store.localization.text("action.add.terminal"),
                            systemImage: "plus"
                        )
                    }
                }

                if !store.data.settings.terminals.isEmpty {
                    ForEach(store.data.settings.terminals) { terminal in
                        terminalRow(terminal)
                    }
                }
            } header: {
                Text(store.localization.text("settings.terminals"))
            }

            Section {
                Text(store.localization.text("settings.editors.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker(
                    store.localization.text("settings.default.editor"),
                    selection: defaultEditorBinding
                ) {
                    Text(store.localization.text("settings.default.editor.none"))
                        .tag(Optional<UUID>.none)
                    ForEach(store.data.settings.editors) { editor in
                        Text(editor.name).tag(Optional(editor.id))
                    }
                }

                HStack {
                    Button {
                        store.scanEditors()
                    } label: {
                        if store.isScanningEditors {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.localization.text("action.scan.editors") + "…")
                        } else {
                            Label(
                                store.localization.text("action.scan.editors"),
                                systemImage: "magnifyingglass"
                            )
                        }
                    }
                    .disabled(store.isScanningEditors)

                    Button {
                        showAddEditor = true
                    } label: {
                        Label(
                            store.localization.text("action.add.editor"),
                            systemImage: "plus"
                        )
                    }
                }

                if store.data.settings.editors.isEmpty {
                    Text(store.localization.text("settings.editors.empty"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.data.settings.editors) { editor in
                        editorRow(editor)
                    }
                }
            } header: {
                Text(store.localization.text("settings.editors"))
            }

            Section {
                Toggle(
                    store.localization.text("settings.herdr.enable"),
                    isOn: herdrEnabledBinding
                )

                Text(
                    store.isHerdrAvailable
                        ? store.localization.text("settings.herdr.status.ok")
                        : store.localization.text("settings.herdr.status.missing")
                )
                .font(.caption)
                .foregroundStyle(store.isHerdrAvailable ? Color.secondary : Color.orange)

                if store.data.settings.herdrEnabled {
                    Text(store.localization.text("settings.herdr.path.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField(
                        store.localization.text("settings.herdr.path"),
                        text: herdrPathBinding
                    )
                    .textFieldStyle(.roundedBorder)

                    Toggle(
                        store.localization.text("settings.herdr.session"),
                        isOn: herdrSessionBinding
                    )
                    .disabled(!store.isHerdrAvailable)
                }
            } header: {
                Text(store.localization.text("settings.herdr"))
            }
        }
        .formStyle(.grouped)
    }

    private var countsTab: some View {
        Form {
            Section {
                Text(store.localization.text("settings.counts.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if store.entriesWithLaunchCounts.isEmpty {
                    Text(store.localization.text("settings.counts.empty"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.entriesWithLaunchCounts) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.name)
                                Text(entry.displayPath)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("\(entry.launchCount)")
                                .font(.body.monospacedDigit().weight(.medium))
                                .foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                store.clearLaunchCount(for: entry.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help(store.localization.text("settings.counts.clear.one"))
                        }
                    }

                    Button(role: .destructive) {
                        store.clearAllLaunchCounts()
                    } label: {
                        Label(
                            store.localization.text("settings.counts.clear.all"),
                            systemImage: "trash"
                        )
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func terminalRow(_ terminal: TerminalApp) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(terminal.name)
                    if store.data.settings.defaultTerminalID == terminal.id {
                        Text(store.localization.text("badge.default"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    if terminal.isCustom {
                        Text(store.localization.text("badge.custom"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
                Text(terminal.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if store.data.settings.defaultTerminalID != terminal.id {
                Button(store.localization.text("action.set.default")) {
                    store.setDefaultTerminal(terminal.id)
                }
                .controlSize(.small)
            }
            if terminal.isCustom {
                Button(role: .destructive) {
                    store.removeTerminal(terminal.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private func editorRow(_ editor: EditorApp) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(editor.name)
                    if store.data.settings.defaultEditorID == editor.id {
                        Text(store.localization.text("badge.default"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    if editor.isCustom {
                        Text(store.localization.text("badge.custom"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    if !editor.exists {
                        Text(store.localization.text("status.missing"))
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                Text(editor.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if store.data.settings.defaultEditorID != editor.id {
                Button(store.localization.text("action.set.default")) {
                    store.setDefaultEditor(editor.id)
                }
                .controlSize(.small)
            }
            Button(role: .destructive) {
                store.removeEditor(editor.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
    }

    // MARK: - Bindings

    private var themeBinding: Binding<AppTheme> {
        Binding(
            get: { store.data.settings.theme },
            set: { value in store.updateSettings { $0.theme = value } }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { store.data.settings.language },
            set: { value in store.updateSettings { $0.language = value } }
        )
    }

    private var menuBarBinding: Binding<Bool> {
        Binding(
            get: { store.data.settings.showMenuBarIcon },
            set: { value in store.updateSettings { $0.showMenuBarIcon = value } }
        )
    }

    private var menuBarClickBinding: Binding<MenuBarClickAction> {
        Binding(
            get: {
                let current = store.data.settings.menuBarClickAction
                if current == .herdr, !store.isHerdrActive {
                    return .terminal
                }
                return current
            },
            set: { value in store.updateSettings { $0.menuBarClickAction = value } }
        )
    }

    private var recentLimitBinding: Binding<Int> {
        Binding(
            get: { store.data.settings.recentLimit },
            set: { value in
                store.updateSettings { $0.recentLimit = AppSettings.clampMenuLimit(value) }
            }
        )
    }

    private var frequentLimitBinding: Binding<Int> {
        Binding(
            get: { store.data.settings.frequentLimit },
            set: { value in
                store.updateSettings { $0.frequentLimit = AppSettings.clampMenuLimit(value) }
            }
        )
    }

    private var defaultTerminalBinding: Binding<UUID?> {
        Binding(
            get: { store.data.settings.defaultTerminalID },
            set: { store.setDefaultTerminal($0) }
        )
    }

    private var defaultEditorBinding: Binding<UUID?> {
        Binding(
            get: { store.data.settings.defaultEditorID },
            set: { store.setDefaultEditor($0) }
        )
    }

    private var herdrEnabledBinding: Binding<Bool> {
        Binding(
            get: { store.data.settings.herdrEnabled },
            set: { value in store.updateSettings { $0.herdrEnabled = value } }
        )
    }

    private var herdrPathBinding: Binding<String> {
        Binding(
            get: { store.data.settings.herdrPath },
            set: { value in store.updateSettings { $0.herdrPath = value } }
        )
    }

    private var herdrSessionBinding: Binding<Bool> {
        Binding(
            get: { store.data.settings.herdrUseNamedSession },
            set: { value in store.updateSettings { $0.herdrUseNamedSession = value } }
        )
    }
}

struct AddTerminalView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.localization.text("dialog.add.terminal"))
                .font(.title3.weight(.semibold))

            TextField(store.localization.text("field.name"), text: $name)
                .textFieldStyle(.roundedBorder)

            HStack {
                TextField(store.localization.text("field.path"), text: $path)
                    .textFieldStyle(.roundedBorder)
                Button(store.localization.text("action.choose.folder")) {
                    chooseApp()
                }
            }

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) { dismiss() }
                Button(store.localization.text("action.save")) {
                    store.addTerminal(TerminalApp(name: name, path: path, isCustom: true))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.isEmpty || path.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.isEmpty {
                name = url.deletingPathExtension().lastPathComponent
            }
        }
    }
}

struct AddEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.localization.text("dialog.add.editor"))
                .font(.title3.weight(.semibold))

            TextField(store.localization.text("field.name"), text: $name)
                .textFieldStyle(.roundedBorder)

            HStack {
                TextField(store.localization.text("field.path"), text: $path)
                    .textFieldStyle(.roundedBorder)
                Button(store.localization.text("action.choose.folder")) {
                    chooseApp()
                }
            }

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) { dismiss() }
                Button(store.localization.text("action.save")) {
                    let bundleID = Bundle(path: path)?.bundleIdentifier
                    store.addEditor(
                        EditorApp(name: name, path: path, bundleIdentifier: bundleID, isCustom: true)
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.isEmpty || path.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.isEmpty {
                name = url.deletingPathExtension().lastPathComponent
            }
        }
    }
}
