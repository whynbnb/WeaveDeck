import AppKit
import SwiftUI

enum EntryEditorPresentation: Identifiable, Equatable {
    case add(draft: AppStore.EntryDraft?)
    case edit(PathEntry)

    var id: String {
        switch self {
        case .add(let draft):
            return "add-\(draft?.id.uuidString ?? "new")"
        case .edit(let entry):
            return "edit-\(entry.id.uuidString)"
        }
    }
}

struct EntryEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let mode: EntryEditorPresentation

    @State private var name: String
    @State private var path: String
    @State private var kind: PathKind
    @State private var tags: [String]
    @State private var notes: String
    @State private var includeInGitPage: Bool

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    init(
        presentation: EntryEditorPresentation,
        selectedKind: PathKind? = nil,
        selectedTag: String? = nil
    ) {
        self.mode = presentation
        switch presentation {
        case .edit(let entry):
            _name = State(initialValue: entry.name)
            _path = State(initialValue: entry.path)
            _kind = State(initialValue: entry.kind)
            _tags = State(initialValue: entry.tags)
            _notes = State(initialValue: entry.notes)
            _includeInGitPage = State(initialValue: entry.includeInGitPage)
        case .add(let draft):
            if let draft {
                _name = State(initialValue: draft.name)
                _path = State(initialValue: draft.path)
                _kind = State(initialValue: draft.kind)
                _tags = State(initialValue: draft.tags)
                _includeInGitPage = State(
                    initialValue: draft.includeInGitPage ?? (draft.kind != .workspace)
                )
            } else {
                let k = selectedKind ?? .project
                _name = State(initialValue: "")
                _path = State(initialValue: "")
                _kind = State(initialValue: k)
                if let selectedTag {
                    _tags = State(initialValue: [selectedTag])
                } else {
                    _tags = State(initialValue: [])
                }
                _includeInGitPage = State(initialValue: k != .workspace)
            }
            _notes = State(initialValue: "")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.localization.text(isEditing ? "dialog.edit.entry" : "dialog.add.entry"))
                .font(.title3.weight(.semibold))

            labeled(store.localization.text("field.name")) {
                TextField("", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            labeled(store.localization.text("field.kind")) {
                Picker("", selection: $kind) {
                    ForEach(PathKind.allCases) { item in
                        Text(store.localization.text(item.displayKey)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            labeled(store.localization.text("field.path")) {
                HStack {
                    TextField("", text: $path)
                        .textFieldStyle(.roundedBorder)
                    Button(store.localization.text("action.choose.folder")) {
                        chooseFolder()
                    }
                }
            }

            labeled(store.localization.text("field.tags")) {
                TagEditorView(
                    tags: $tags,
                    suggestions: store.allTags,
                    placeholder: store.localization.text("tags.placeholder"),
                    addTitle: store.localization.text("tags.add")
                )
            }

            labeled(store.localization.text("field.notes")) {
                TextEditor(text: $notes)
                    .font(.body)
                    .frame(minHeight: 80)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.25))
                    )
            }

            Toggle(isOn: $includeInGitPage) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.localization.text("field.include.git.page"))
                    Text(store.localization.text("field.include.git.page.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: kind) { newKind in
                // Only auto-adjust when adding; editing keeps user choice unless kind flips to workspace.
                if !isEditing {
                    includeInGitPage = newKind != .workspace
                }
            }

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) {
                    store.clearPendingDraft()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(store.localization.text("action.save")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.isEmpty {
                name = url.lastPathComponent
            }
        }
    }

    private func save() {
        let cleanTags = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && PathKind(rawValue: $0.lowercased()) == nil }

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .edit(var existing):
            existing.name = cleanName
            existing.path = path
            existing.kind = kind
            existing.tags = cleanTags
            existing.notes = notes
            existing.includeInGitPage = includeInGitPage
            store.updateEntry(existing)
        case .add:
            store.addEntry(
                PathEntry(
                    name: cleanName,
                    path: path,
                    kind: kind,
                    tags: cleanTags,
                    notes: notes,
                    includeInGitPage: includeInGitPage
                )
            )
        }
        store.clearPendingDraft()
        dismiss()
    }
}
