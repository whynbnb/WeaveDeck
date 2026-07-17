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
    @State private var tagsText: String
    @State private var notes: String

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    init(presentation: EntryEditorPresentation, selectedTag: String? = nil) {
        self.mode = presentation
        switch presentation {
        case .edit(let entry):
            _name = State(initialValue: entry.name)
            _path = State(initialValue: entry.path)
            _kind = State(initialValue: entry.kind)
            _tagsText = State(initialValue: entry.tags.joined(separator: ", "))
            _notes = State(initialValue: entry.notes)
        case .add(let draft):
            if let draft {
                _name = State(initialValue: draft.name)
                _path = State(initialValue: draft.path)
                _kind = State(initialValue: draft.kind)
            } else if let selectedTag, let kindFromTag = PathKind(rawValue: selectedTag) {
                _name = State(initialValue: "")
                _path = State(initialValue: "")
                _kind = State(initialValue: kindFromTag)
            } else {
                _name = State(initialValue: "")
                _path = State(initialValue: "")
                _kind = State(initialValue: .project)
            }
            _tagsText = State(initialValue: "")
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
                TextField("", text: $tagsText)
                    .textFieldStyle(.roundedBorder)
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
        .frame(width: 500)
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
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != PathKind.project.rawValue && $0 != PathKind.workspace.rawValue }

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .edit(var existing):
            existing.name = cleanName
            existing.path = path
            existing.kind = kind
            existing.tags = tags
            existing.notes = notes
            store.updateEntry(existing)
        case .add:
            store.addEntry(
                PathEntry(
                    name: cleanName,
                    path: path,
                    kind: kind,
                    tags: tags,
                    notes: notes
                )
            )
        }
        store.clearPendingDraft()
        dismiss()
    }
}
