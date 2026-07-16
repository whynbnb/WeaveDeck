import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showAddTerminal = false

    var body: some View {
        Form {
            Section(store.localization.text("settings.appearance")) {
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
            }

            Section {
                Text(store.localization.text("settings.scan.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker(store.localization.text("settings.default.terminal"), selection: defaultTerminalBinding) {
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
                            Label(store.localization.text("action.scan.terminals"), systemImage: "magnifyingglass")
                        }
                    }
                    .disabled(store.isScanningTerminals)

                    Button {
                        showAddTerminal = true
                    } label: {
                        Label(store.localization.text("action.add.terminal"), systemImage: "plus")
                    }
                }

                if !store.data.settings.terminals.isEmpty {
                    ForEach(store.data.settings.terminals) { terminal in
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
                }
            } header: {
                Text(store.localization.text("settings.terminals"))
            }
        }
        .formStyle(.grouped)
        .navigationTitle(store.localization.text("nav.settings"))
        .sheet(isPresented: $showAddTerminal) {
            AddTerminalView()
                .environmentObject(store)
        }
    }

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

    private var defaultTerminalBinding: Binding<UUID?> {
        Binding(
            get: { store.data.settings.defaultTerminalID },
            set: { store.setDefaultTerminal($0) }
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
        .frame(width: 460)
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
