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
    @State private var tags: [String]
    @State private var notes: String
    @State private var includeInGitPage: Bool

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    init(
        presentation: EntryEditorPresentation,
        selectedTag: String? = nil
    ) {
        self.mode = presentation
        switch presentation {
        case .edit(let entry):
            _name = State(initialValue: entry.name)
            _path = State(initialValue: entry.path)
            _tags = State(initialValue: entry.tags)
            _notes = State(initialValue: entry.notes)
            _includeInGitPage = State(initialValue: entry.includeInGitPage)
        case .add(let draft):
            if let draft {
                _name = State(initialValue: draft.name)
                _path = State(initialValue: draft.path)
                _tags = State(initialValue: draft.tags)
            } else {
                _name = State(initialValue: "")
                _path = State(initialValue: "")
                if let selectedTag {
                    _tags = State(initialValue: [selectedTag])
                } else {
                    _tags = State(initialValue: [])
                }
            }
            _includeInGitPage = State(initialValue: true)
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

            labeled(store.localization.text("field.path")) {
                HStack {
                    TextField("", text: $path)
                        .textFieldStyle(.roundedBorder)
                    Button(store.localization.text("action.choose.folder")) {
                        chooseFolder()
                    }
                }
                if !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   !PathEntry.isGitRepository(at: path) {
                    HStack(spacing: 8) {
                        Text(store.localization.text("drop.not.git"))
                            .font(.caption)
                            .foregroundStyle(.red)
                        Spacer(minLength: 0)
                        Button(store.localization.text("scan.switch")) {
                            store.queueScan(path: path)
                            dismiss()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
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
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !PathEntry.isGitRepository(at: path)
                    )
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
            // A parent folder is not a repo itself: scan inside it instead of
            // forcing the user to add each child manually.
            if !PathEntry.isGitRepository(at: url.path) {
                store.queueScan(path: url.path)
                dismiss()
            }
        }
    }

    private func save() {
        let cleanTags = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .edit(var existing):
            existing.name = cleanName
            existing.path = path
            existing.tags = cleanTags
            existing.notes = notes
            existing.includeInGitPage = includeInGitPage
            guard store.updateEntry(existing) else { return }
        case .add:
            let entry = PathEntry(
                name: cleanName,
                path: path,
                tags: cleanTags,
                notes: notes,
                includeInGitPage: includeInGitPage
            )
            guard store.addEntry(entry) else { return }
        }
        store.clearPendingDraft()
        dismiss()
    }
}
